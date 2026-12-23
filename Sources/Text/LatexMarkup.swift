import Foundation

/// 把 LaTeX 正文里的排版命令转成 Markdown。公式此时已经换成占位符，不受影响。
enum LatexMarkup {
    private static let marker =
        "\\\\(?:(?:part|chapter|section|subsection|subsubsection|paragraph|title|textbf|textit|texttt|textsc|"
        + "textrm|text|emph|underline|footnote|caption|label|ref|eqref|cite[a-z]*|href|url|begin|end|"
        + "documentclass|usepackage)\\*?\\s*[\\[{]"
        + "|(?:item|noindent|centering|maketitle|par|hline|toprule|midrule|bottomrule|quad|ldots|LaTeX|TeX)(?![A-Za-z]))"

    private static let structure =
        "\\\\(?:(?:part|chapter|section|subsection|subsubsection|begin|documentclass)\\*?\\s*[\\[{]|item(?![A-Za-z]))"
    private static let markdownMarks =
        "(?m)^ {0,3}(?:#{1,6}\\s|[-*+]\\s|>\\s|\\|)|\\*\\*|~~|\\uE005"

    static func looksLikeLatex(_ text: String) -> Bool { text.matches(pattern: marker) }

    static func toMarkdown(_ text: String) -> String {
        guard looksLikeLatex(text) else { return text }
        let source = text
            .replacing(pattern: "(?m)^\\s*%.*\\n?", with: "")
            .replacing(pattern: "``(.*?)''", with: "“$1”", options: .dotMatchesLineSeparators)
        // Markdown 里夹着个别命令时，只处理命令，花括号、波浪号和连字符都不动。
        let isMarkdown = !text.matches(pattern: structure) && text.matches(pattern: markdownMarks)
        var converter = Converter(chars: Array(source), chinese: source.containsCJK, commandsOnly: isMarkdown)
        return converter.convert()
            .replacing(pattern: "[ \\t]+\\n", with: "\n")
            .trimmed
    }

    private struct Converter {
        let chars: [Character]
        let chinese: Bool
        let commandsOnly: Bool
        var position = 0
        /// 每层列表的下一个编号；无序列表为 nil。
        var lists: [Int?] = []

        init(chars: [Character], chinese: Bool, commandsOnly: Bool = false) {
            self.chars = chars
            self.chinese = chinese
            self.commandsOnly = commandsOnly
        }

        mutating func convert() -> String {
            var output = ""
            while position < chars.count {
                let char = chars[position]
                if position == 0 || chars[position - 1] == "\n", let line = ruleLine() {
                    output += line
                    position += line.count
                    continue
                }
                switch char {
                case "\\":
                    output += command()
                case _ where commandsOnly:
                    output.append(char)
                    position += 1
                case "{", "}":
                    position += 1
                case "~":
                    output += " "
                    position += 1
                case "-" where hasPrefix("---"):
                    output += "—"
                    position += 3
                case "-" where hasPrefix("--"):
                    output += "–"
                    position += 2
                default:
                    output.append(char)
                    position += 1
                }
            }
            return output
        }

        /// Markdown 的表格分隔行和分隔线，连字符不能当破折号处理。
        private func ruleLine() -> String? {
            guard "|-: ".contains(chars[position]) else { return nil }
            let line = String(chars[position...].prefix { $0 != "\n" })
            let isRule = line.matches(pattern: "^\\s*-{3,}\\s*$")
                || (line.contains("|") && line.matches(pattern: "^\\s*\\|?\\s*:?-+:?\\s*(\\|\\s*:?-+:?\\s*)*\\|?\\s*$"))
            return isRule ? line : nil
        }

        private mutating func command() -> String {
            position += 1
            guard position < chars.count else { return "" }
            let first = chars[position]
            guard first.isASCIILetter else {
                position += 1
                switch first {
                case "\\":
                    _ = optionalArgument()
                    return "\n"
                case " ", ",", ";", ":", "\n": return " "
                case "!", "/", "-": return ""
                case "%", "&": return String(first)
                // 这些字符在 Markdown 里有含义，继续保留转义。
                default: return "\\\(first)"
                }
            }
            var name = ""
            while position < chars.count, chars[position].isASCIILetter {
                name.append(chars[position])
                position += 1
            }
            if position < chars.count, chars[position] == "*" { position += 1 }
            return expand(name)
        }

        private mutating func expand(_ name: String) -> String {
            switch name {
            case "title", "part", "chapter": return heading(1)
            case "section": return heading(2)
            case "subsection": return heading(3)
            case "subsubsection": return heading(4)
            case "paragraph", "subparagraph": return "\n\n**\(converted())** "
            case "textbf": return wrapped("**")
            case "textit", "emph", "textsl": return wrapped("*")
            case "texttt": return wrapped("`")
            case "footnote":
                let note = converted()
                return note.isEmpty ? "" : chinese ? "（\(note)）" : " (\(note))"
            case "caption": return "\n\n\(converted())\n\n"
            case "href":
                let link = argument() ?? ""
                return "[\(converted())](\(link))"
            case "url": return argument() ?? ""
            case "label", "ref", "eqref", "pageref", "autoref", "cref", "Cref", "input", "include",
                 "includegraphics", "bibliography", "bibliographystyle", "pagestyle", "thispagestyle",
                 "vspace", "hspace", "documentclass", "usepackage", "cline", "cmidrule":
                dropArguments(1)
                return ""
            case _ where name.hasPrefix("cite"):
                dropArguments(1)
                return ""
            case "setlength", "setcounter", "addtocounter", "renewcommand", "newcommand":
                dropArguments(2)
                return ""
            case "multicolumn", "multirow":
                dropArguments(2)
                return converted()
            case "begin": return beginEnvironment()
            case "end":
                let environment = argument() ?? ""
                if ["itemize", "enumerate", "description"].contains(environment), !lists.isEmpty { lists.removeLast() }
                return "\n\n"
            case "item": return item()
            case "par", "newpage", "clearpage", "bigskip", "medskip", "smallskip": return "\n\n"
            case "newline", "linebreak": return "\n"
            case "quad", "qquad", "enspace", "thinspace", "space": return " "
            case "ldots", "dots", "textellipsis": return "…"
            case "LaTeX", "TeX": return name
            case "textbackslash": return "\\\\"
            case "textasciitilde": return "\\~"
            // 不认识的命令去掉名字，花括号里的文字照常保留。
            default: return commandsOnly ? "\\\(name)" : ""
            }
        }

        private mutating func heading(_ level: Int) -> String {
            _ = optionalArgument()
            return "\n\n\(String(repeating: "#", count: level)) \(converted())\n\n"
        }

        private mutating func wrapped(_ mark: String) -> String {
            let content = converted()
            return content.isEmpty ? "" : "\(mark)\(content)\(mark)"
        }

        private mutating func item() -> String {
            let label = optionalArgument().map { Self.convert($0, chinese: chinese) }
            let indent = String(repeating: "   ", count: max(0, lists.count - 1))
            var bullet = "- "
            if let last = lists.last, let number = last {
                bullet = "\(number). "
                lists[lists.count - 1] = number + 1
            }
            skipSpaces()
            return "\n\(indent)\(bullet)" + (label.map { "**\($0)** " } ?? "")
        }

        private mutating func beginEnvironment() -> String {
            let fullName = argument() ?? ""
            let name = fullName.replacingOccurrences(of: "*", with: "")
            let titles: [String: (String, String)] = [
                "theorem": ("定理", "Theorem"), "lemma": ("引理", "Lemma"), "proof": ("证明", "Proof"),
                "definition": ("定义", "Definition"), "corollary": ("推论", "Corollary"),
                "proposition": ("命题", "Proposition"), "example": ("例", "Example"), "remark": ("注", "Remark"),
                "abstract": ("摘要", "Abstract"),
            ]
            switch name {
            case "itemize", "description":
                _ = optionalArgument()
                lists.append(nil)
                return "\n"
            case "enumerate":
                _ = optionalArgument()
                lists.append(1)
                return "\n"
            case "tabular", "tabularx", "longtable":
                return table(environment: fullName)
            default:
                let option = optionalArgument().map { Self.convert($0, chinese: chinese) }
                if name == "minipage" || name == "multicols" { dropArguments(1) }
                guard let title = titles[name] else { return "\n\n" }
                let label = chinese ? title.0 : title.1
                return "\n\n**\(label)\(option.map { chinese ? "（\($0)）" : " (\($0))" } ?? "")** "
            }
        }

        private mutating func table(environment: String) -> String {
            _ = optionalArgument()
            dropArguments(["tabularx", "tabular*"].contains(environment) ? 2 : 1)
            guard let raw = rawBody(of: environment) else { return "\n\n" }
            let body = raw
                .replacing(pattern: "\\\\(hline|toprule|midrule|bottomrule|endhead|endfirsthead|endfoot|endlastfoot)(?![A-Za-z])", with: "")
                .replacing(pattern: "\\\\(cline|cmidrule)(\\([^)]*\\))?\\{[^}]*\\}", with: "")
            let rows = body.replacing(pattern: "\\\\\\\\(\\[[^\\]]*\\])?|\\\\tabularnewline", with: "\u{E002}")
                .components(separatedBy: "\u{E002}")
                .map { row in
                    row.replacingOccurrences(of: "\\&", with: "\u{E003}")
                        .components(separatedBy: "&")
                        .map { cell in
                            Self.convert(cell.replacingOccurrences(of: "\u{E003}", with: "\\&"), chinese: chinese)
                                .replacing(pattern: "\\s+", with: " ").trimmed
                                .replacingOccurrences(of: "|", with: "\\|")
                        }
                }
                .filter { !$0.allSatisfy(\.isEmpty) }
            guard let header = rows.first else { return "" }
            let width = rows.map(\.count).max() ?? header.count
            func line(_ cells: [String]) -> String {
                "| " + (cells + Array(repeating: "", count: width - cells.count)).joined(separator: " | ") + " |"
            }
            let separator = "|" + String(repeating: " --- |", count: width)
            return "\n\n" + ([line(header), separator] + rows.dropFirst().map(line)).joined(separator: "\n") + "\n\n"
        }

        // MARK: 参数

        static func convert(_ text: String, chinese: Bool) -> String {
            var nested = Converter(chars: Array(text), chinese: chinese)
            return nested.convert()
        }

        private mutating func converted() -> String {
            Self.convert(argument() ?? "", chinese: chinese).trimmed
        }

        private func hasPrefix(_ text: String) -> Bool {
            let marker = Array(text)
            return position + marker.count <= chars.count && Array(chars[position..<(position + marker.count)]) == marker
        }

        private mutating func skipSpaces() {
            while position < chars.count, chars[position].isWhitespace { position += 1 }
        }

        private mutating func argument() -> String? { delimited("{", "}") }
        private mutating func optionalArgument() -> String? { delimited("[", "]") }

        private mutating func dropArguments(_ count: Int) {
            _ = optionalArgument()
            for _ in 0..<count { _ = argument() }
        }

        private mutating func delimited(_ open: Character, _ close: Character) -> String? {
            var index = position
            while index < chars.count, chars[index] == " " { index += 1 }
            guard index < chars.count, chars[index] == open else { return nil }
            let start = index + 1
            var depth = 0
            while index < chars.count {
                if chars[index] == "\\" {
                    index += 2
                    continue
                }
                if chars[index] == open { depth += 1 }
                if chars[index] == close {
                    depth -= 1
                    if depth == 0 {
                        position = index + 1
                        return String(chars[start..<index])
                    }
                }
                index += 1
            }
            return nil
        }

        /// 找不到结尾时返回 nil，不移动位置，后面的正文照常处理。
        private mutating func rawBody(of environment: String) -> String? {
            let end = Array("\\end{\(environment)}")
            var index = position
            while index + end.count <= chars.count {
                if Array(chars[index..<(index + end.count)]) == end {
                    let body = String(chars[position..<index])
                    position = index + end.count
                    return body
                }
                index += 1
            }
            return nil
        }
    }
}
