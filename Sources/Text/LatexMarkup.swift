import Foundation

/// 把 LaTeX 正文里的排版命令转成 Markdown。公式此时已经换成占位符，不受影响。
enum LatexMarkup {
    private static let marker =
        "\\\\(?:(?:part|chapter|section|subsection|subsubsection|paragraph|title|textbf|textit|texttt|textsc|"
        + "textrm|text|emph|underline|footnote|caption|label|ref|eqref|cite[a-z]*|href|url|begin|end|"
        + "documentclass|usepackage|textcolor|colorbox|fcolorbox|color|definecolor)\\*?\\s*[\\[{]"
        + "|(?:item|noindent|centering|maketitle|par|hline|toprule|midrule|bottomrule|quad|ldots|LaTeX|TeX)(?![A-Za-z]))"

    private static let structure =
        "\\\\(?:(?:part|chapter|section|subsection|subsubsection|begin|documentclass)\\*?\\s*[\\[{]|item(?![A-Za-z]))"
    private static let markdownMarks =
        "(?m)^ {0,3}(?:#{1,6}\\s|[-*+]\\s|>\\s|\\|)|\\*\\*|~~|\\uE005"

    /// 真实排版里也不显示文字的命令。校对时照常省略，不当成丢失的内容。
    private static let invisibleCommands: Set<String> = [
        "noindent", "indent", "centering", "raggedright", "raggedleft", "maketitle", "appendix",
        "hline", "toprule", "midrule", "bottomrule", "hfill", "vfill", "hfil", "vfil",
        "pagebreak", "nopagebreak", "nobreak", "allowbreak", "columnbreak", "leavevmode", "strut", "relax", "protect",
        "singlespacing", "onehalfspacing", "doublespacing", "sloppy", "displaystyle", "textstyle",
        "tiny", "scriptsize", "footnotesize", "small", "normalsize", "large", "Large", "LARGE", "huge", "Huge",
        "selectfont", "rmfamily", "sffamily", "scshape", "sf", "sc",
    ]
    /// 只影响字体或位置的命令，去掉后文字不变。
    private static let transparentCommands: Set<String> = [
        "text", "textrm", "textsf", "textsc", "mbox", "hbox", "centerline",
    ]
    /// 环境名后面还有几个参数，都不是正文。
    private static let environmentArguments = [
        "minipage": 1, "multicols": 1, "subfigure": 1, "subtable": 1, "adjustbox": 1, "spacing": 1, "wrapfigure": 2, "wraptable": 2,
    ]

    static func looksLikeLatex(_ text: String) -> Bool { text.matches(pattern: marker) }

    static func toMarkdown(_ text: String, purpose: ReadingDocument.Purpose = .reading) -> String {
        // 剪贴板里的文字要先判断像不像 LaTeX；识别时选的就是 LaTeX，不用猜。
        let isLatex = purpose == .proofreading(isMarkdown: false)
        guard isLatex || looksLikeLatex(text) else { return text }
        let source = text
            .replacing(pattern: "(?m)^[ \\t]*%.*\\n?", with: "")
            .replacing(pattern: "``(.*?)''", with: "“$1”", options: .dotMatchesLineSeparators)
        // Markdown 里夹着个别命令时，只处理命令，花括号、波浪号和连字符都不动。
        let isMarkdown = !isLatex && !text.matches(pattern: structure) && text.matches(pattern: markdownMarks)
        var converter = Converter(chars: Array(source), chinese: source.containsCJK,
                                  purpose: purpose, commandsOnly: isMarkdown)
        return converter.convert()
            .replacing(pattern: "[ \\t]+\\n", with: "\n")
            .trimmed
    }

    private struct Converter {
        let chars: [Character]
        let chinese: Bool
        let purpose: ReadingDocument.Purpose
        var commandsOnly = false
        var isCode = false
        /// 在处理命令的参数或表格单元格，不是整篇正文。
        var isNested = false
        var position = 0
        /// 每层列表的下一个编号；无序列表为 nil。
        var lists: [Int?] = []
        /// 每层花括号或环境里还没结束的样式数。最外面一层始终在。
        var openStyles = [0]

        var isProofreading: Bool { purpose != .reading }
        var isLatex: Bool { purpose == .proofreading(isMarkdown: false) }

        mutating func convert() -> String {
            var output = ""
            while position < chars.count {
                let char = chars[position]
                if !isNested, position == 0 || chars[position - 1] == "\n", let line = ruleLine() {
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
                case "{":
                    openStyles.append(0)
                    position += 1
                case "}":
                    output += endGroup()
                    position += 1
                case "`" where isLatex && !isCode:
                    output += "‘"
                    position += 1
                case "'" where isLatex && !isCode:
                    output += "’"
                    position += 1
                case "%" where isLatex:
                    output += comment()
                // 这些字符在 LaTeX 里就是普通文字，不能被当成 Markdown。
                case _ where isLatex && "*_`[]<>#+".contains(char):
                    output += "\\\(char)"
                    position += 1
                case "~":
                    output += " "
                    position += 1
                case "-" where !isCode && hasPrefix("---"):
                    output += "—"
                    position += 3
                case "-" where !isCode && hasPrefix("--"):
                    output += "–"
                    position += 2
                default:
                    output.append(char)
                    position += 1
                }
            }
            while openStyles.count > 1 { output += endGroup() }
            return output + String(repeating: TextStyle.close, count: openStyles[0])
        }

        private mutating func endGroup() -> String {
            guard openStyles.count > 1 else { return "" }
            return String(repeating: TextStyle.close, count: openStyles.removeLast())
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
            let start = position
            position += 1
            guard position < chars.count else { return "" }
            let first = chars[position]
            guard first.isASCIILetter else {
                position += 1
                if isLatex, let mark = LatexStyles.accents[String(first)], let letter = accented(mark) { return letter }
                switch first {
                case "\\":
                    // \\* 是不允许分页的换行。剪贴板里的文字可能混着 Markdown，那时 * 是斜体。
                    if isLatex, hasPrefix("*") { position += 1 }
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
            return expand(name, from: start)
        }

        private mutating func expand(_ name: String, from start: Int) -> String {
            if isProofreading, let styled = proofread(name) { return styled }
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
            case "url":
                let link = argument() ?? ""
                return isLatex ? Self.escaped(link) : link
            case "label", "bibliographystyle", "pagestyle", "thispagestyle",
                 "vspace", "hspace", "documentclass", "usepackage", "cline", "cmidrule",
                 "color", "cellcolor", "rowcolor", "columncolor":
                dropArguments(1)
                return ""
            case "ref", "eqref", "pageref", "autoref", "cref", "Cref", "input", "include", "includegraphics", "bibliography",
                 _ where name.hasPrefix("cite"):
                dropArguments(1)
                return isProofreading ? literal(from: start) : ""
            case "setlength", "setcounter", "addtocounter", "renewcommand", "newcommand":
                dropArguments(2)
                return ""
            case "definecolor":
                dropArguments(3)
                return ""
            case "multicolumn", "multirow", "resizebox":
                dropArguments(2)
                return converted()
            case "scalebox", "parbox", "raisebox":
                dropArguments(1)
                return converted()
            case "makebox", "framebox", "makecell", "thead", "shortstack": return converted()
            case "textcolor", "colorbox":
                let color = color()
                return styled(name == "colorbox" ? .box(color) : .text(color))
            case "fcolorbox":
                _ = color()
                return styled(.box(color()))
            case "begin": return beginEnvironment()
            case "end":
                let environment = argument() ?? ""
                if ["itemize", "enumerate", "description"].contains(environment), !lists.isEmpty { lists.removeLast() }
                return endGroup() + "\n\n"
            case "item": return item()
            case "par", "newpage", "clearpage", "bigskip", "medskip", "smallskip": return "\n\n"
            case "newline", "linebreak": return "\n"
            case "quad", "qquad", "enspace", "thinspace", "space": return " "
            case "ldots", "dots", "textellipsis": return "…"
            case "LaTeX", "TeX": return name
            case "textbackslash": return "\\\\"
            case "textasciitilde": return "\\~"
            // 不认识的命令：朗读时去掉名字，留下花括号里的文字；校对时连参数一起原样标出来。
            default:
                if commandsOnly { return "\\\(name)" }
                guard isProofreading, !LatexMarkup.invisibleCommands.contains(name),
                      !LatexMarkup.transparentCommands.contains(name) else { return "" }
                while position < chars.count, "{[".contains(chars[position]) {
                    guard (argument() ?? optionalArgument()) != nil else { break }
                }
                return literal(from: start)
            }
        }

        /// 校对时按排版效果显示。返回 nil 表示和朗读时一样处理。
        private mutating func proofread(_ name: String) -> String? {
            if let style = LatexStyles.commands[name] {
                return styled(style)
            }
            guard isLatex else { return nil }
            if let style = LatexStyles.declarations[name] { return declare(style) }
            if name == "color" {
                let color = color()
                return declare(.text(color))
            }
            if let symbol = LatexStyles.symbols[name] {
                skipBlanks()
                return symbol
            }
            return LatexStyles.accents[name].flatMap { accented($0) }
        }

        /// 朗读时只留下文字。
        private mutating func styled(_ style: TextStyle) -> String {
            guard isProofreading else { return converted() }
            skipOptions()
            return style.wrap(nested(argument() ?? "", isCode: isCode || style == .code).trimmed)
        }

        private mutating func declare(_ style: TextStyle) -> String {
            skipBlanks()
            openStyles[openStyles.count - 1] += 1
            return style.opening
        }

        private mutating func color() -> String? {
            let model = optionalArgument()
            return argument().flatMap { LatexStyles.color($0, model: model) }
        }

        /// 重音命令后面是一个字母，可以带花括号。不是字母就不移动位置。
        private mutating func accented(_ mark: Character) -> String? {
            let start = position
            let base = argument().map { nested($0) } ?? {
                skipBlanks()
                guard position < chars.count else { return "" }
                position += 1
                return String(chars[position - 1])
            }()
            guard let first = base.first, first.isLetter, !first.isCJK else {
                position = start
                return nil
            }
            return "\(first == "ı" ? "i" : first)\(mark)".precomposedStringWithCanonicalMapping + base.dropFirst()
        }

        /// 行尾的 % 只用来隔开换行，直接去掉。后面还有字时，多半是识别结果漏了转义，编译后会消失，要标出来。
        private mutating func comment() -> String {
            let start = position
            while position < chars.count, chars[position] != "\n" { position += 1 }
            guard String(chars[(start + 1)..<position]).trimmed.isEmpty else { return literal(from: start) }
            let next = chars[position...].dropFirst().first { $0 != " " && $0 != "\t" }
            if next != "\n" { skipSpaces() }
            return ""
        }

        /// 从 start 到当前位置的原文。
        private func literal(from start: Int) -> String {
            let source = String(chars[start..<position]).replacing(pattern: "\\s+", with: " ").trimmed
            return TextStyle.unsupported.wrap(Self.escaped(source))
        }

        private static func escaped(_ text: String) -> String {
            text.replacing(pattern: "([!-/:-@\\[-`{-~])", with: "\\\\$1")
        }

        private mutating func heading(_ level: Int) -> String {
            return "\n\n\(String(repeating: "#", count: level)) \(converted())\n\n"
        }

        private mutating func wrapped(_ mark: String) -> String {
            let content = converted()
            return content.isEmpty ? "" : "\(mark)\(content)\(mark)"
        }

        private mutating func item() -> String {
            let label = optionalArgument().map { nested($0) }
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
            openStyles.append(0)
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
                openStyles.removeLast()
                return table(environment: fullName)
            default:
                let option = optionalArgument().map { nested($0) }
                if let count = LatexMarkup.environmentArguments[name] { dropArguments(count) }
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
                .replacing(pattern: "\\\\(hline|toprule|midrule|bottomrule|endhead|endfirsthead|endfoot|endlastfoot)(?![A-Za-z])(\\[[^\\]]*\\])?", with: "")
                .replacing(pattern: "\\\\(cline|cmidrule)(\\([^)]*\\))?\\{[^}]*\\}", with: "")
            let rows = Self.cells(in: body.replacing(pattern: "\\\\tabularnewline(?![A-Za-z])", with: "\\\\\\\\"))
                .map { row in
                    row.map { nested($0).replacing(pattern: "\\s+", with: " ").trimmed.replacingOccurrences(of: "|", with: "\\|") }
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

        /// 按 \\ 和 & 拆成行和单元格。花括号里的不算，例如网址里的 &。
        private static func cells(in body: String) -> [[String]] {
            func split(ignoringBraces: Bool) -> [[String]]? {
                let chars = Array(body)
                var rows = [[""]]
                var depth = 0
                var index = 0
                func append(_ text: String) { rows[rows.count - 1][rows[rows.count - 1].count - 1] += text }
                while index < chars.count {
                    let isOutside = ignoringBraces || depth == 0
                    let next = index + 1 < chars.count ? chars[index + 1] : nil
                    switch chars[index] {
                    case "\\" where next == "\\" && isOutside:
                        rows.append([""])
                        index += 2
                        if index < chars.count, chars[index] == "*" { index += 1 }
                        if index < chars.count, chars[index] == "[", let end = chars[index...].firstIndex(of: "]") { index = end + 1 }
                        continue
                    case "\\":
                        append("\\" + (next.map(String.init) ?? ""))
                        index += 2
                        continue
                    case "&" where isOutside: rows[rows.count - 1].append("")
                    case let char:
                        if char == "{" { depth += 1 } else if char == "}" { depth -= 1 }
                        append(String(char))
                    }
                    index += 1
                }
                return depth == 0 || ignoringBraces ? rows : nil
            }
            // 花括号不配对时整张表会挤成一格，改为不看花括号。
            return split(ignoringBraces: false) ?? split(ignoringBraces: true) ?? []
        }

        // MARK: 参数

        private func nested(_ text: String, isCode: Bool = false) -> String {
            var converter = Converter(chars: Array(text), chinese: chinese, purpose: purpose,
                                      commandsOnly: isProofreading && commandsOnly, isCode: isCode, isNested: true)
            return converter.convert()
        }

        private mutating func converted() -> String {
            skipOptions()
            return nested(argument() ?? "").trimmed
        }

        private func hasPrefix(_ text: String) -> Bool {
            let marker = Array(text)
            return position + marker.count <= chars.count && Array(chars[position..<(position + marker.count)]) == marker
        }

        private mutating func skipBlanks() {
            while position < chars.count, chars[position] == " " { position += 1 }
        }

        private mutating func skipSpaces() {
            while position < chars.count, chars[position].isWhitespace { position += 1 }
        }

        private mutating func argument() -> String? { delimited("{", "}") }
        private mutating func optionalArgument() -> String? { delimited("[", "]") }

        private mutating func dropArguments(_ count: Int) {
            for _ in 0..<count {
                skipOptions()
                _ = argument()
            }
        }

        /// 跳过必选参数前面的 [..]。后面没有必选参数时，方括号是正文，不动。
        private mutating func skipOptions() {
            let start = position
            while optionalArgument() != nil {}
            let next = chars[position...].first { $0 != " " }
            if next != "{" { position = start }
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
