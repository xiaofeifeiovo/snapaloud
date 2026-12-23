import Foundation

struct MathItem: Equatable {
    var latex: String
    var display: Bool
}

/// 把公式和代码从正文里取出来，原位置换成占位符。
/// 之后清理排版标记时就不会误伤它们，窗口显示和朗读也共用同一份识别结果。
struct ScannedText {
    var text: String
    var maths: [MathItem]
    var codes: [String] = []

    static let open: Character = "\u{E000}"
    static let close: Character = "\u{E001}"
    static let placeholderPattern = "\u{E000}(\\d+)\u{E001}"

    static let codeOpen: Character = "\u{E005}"
    static let codeClose: Character = "\u{E006}"
    static let reserved: Set<Character> = [
        open, close, codeOpen, codeClose, "\u{E002}", "\u{E003}", "\u{E004}",
        TextStyle.open, TextStyle.middle, TextStyle.close,
    ]

    static func placeholder(_ index: Int) -> String { "\(open)\(index)\(close)" }

    /// 清理完排版标记后，把代码原样放回去。
    func restoringCode(in text: String) -> String {
        text.replacingMatches(of: "\(Self.codeOpen)(\\d+)\(Self.codeClose)") { groups in
            Int(groups[1]).flatMap { codes.indices.contains($0) ? codes[$0] : nil } ?? ""
        }
    }
}

enum MathScanner {
    static let mathEnvironments: Set<String> = [
        "equation", "align", "gather", "multline", "eqnarray", "displaymath", "math",
        "alignat", "flalign", "cases", "split", "aligned", "gathered", "dcases",
        "matrix", "pmatrix", "bmatrix", "Bmatrix", "vmatrix", "Vmatrix", "smallmatrix", "array",
    ]

    /// isLatex：已经确定是 LaTeX，单个和成对的反引号是引号，不是代码。
    static func scan(_ raw: String, isLatex: Bool = false) -> ScannedText {
        let cleaned = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .filter { !ScannedText.reserved.contains($0) }
        var scanner = Scanner(chars: Array(cleaned), isLatex: isLatex)
        scanner.run()
        var result = ScannedText(text: scanner.output, maths: scanner.maths, codes: scanner.codes)
        extractBareMath(&result)
        return result
    }

    // MARK: - 有定界符的公式

    private struct Scanner {
        let chars: [Character]
        let isLatex: Bool
        var position = 0
        var output = ""
        var maths: [MathItem] = []
        var codes: [String] = []

        init(chars: [Character], isLatex: Bool) {
            self.chars = chars
            self.isLatex = isLatex
        }

        mutating func run() {
            while position < chars.count {
                let char = chars[position]
                if char == "`" {
                    if copyCode() { continue }
                } else if char == "\\" {
                    if scanBackslash() { continue }
                } else if char == "$" {
                    if scanDollar() { continue }
                }
                output.append(char)
                position += 1
            }
        }

        mutating func emit(_ latex: String, display: Bool, next: Int) {
            let body = latex.replacing(pattern: "\\\\label\\s*\\{[^{}]*\\}", with: "").trimmed
            if !body.isEmpty {
                output += ScannedText.placeholder(maths.count)
                maths.append(MathItem(latex: body, display: display))
            }
            position = next
        }

        mutating func emitCode(_ code: String, next: Int) {
            output += "\(ScannedText.codeOpen)\(codes.count)\(ScannedText.codeClose)"
            codes.append(code)
            position = next
        }

        /// 代码块和行内代码原样保留，里面的 $ 和命令不算公式。
        mutating func copyCode() -> Bool {
            var length = 0
            while position + length < chars.count, chars[position + length] == "`" { length += 1 }
            var index = isLatex && length < 3 ? chars.count : position + length
            while index < chars.count {
                if chars[index] == "`" {
                    var run = 0
                    while index + run < chars.count, chars[index + run] == "`" { run += 1 }
                    if run == length {
                        let content = String(chars[(position + length)..<index])
                        // LaTeX 的引号写作 ``文字''，不是代码。
                        if content.contains("''") || (length < 3 && content.contains("\n\n")) { break }
                        emitCode(String(chars[position..<(index + run)]), next: index + run)
                        return true
                    }
                    index += run
                } else {
                    index += 1
                }
            }
            output += String(repeating: "`", count: length)
            position += length
            return true
        }

        mutating func scanBackslash() -> Bool {
            guard position + 1 < chars.count else { return false }
            switch chars[position + 1] {
            case "(":
                if let end = find("\\)", from: position + 2) {
                    emit(String(chars[(position + 2)..<end]), display: false, next: end + 2)
                    return true
                }
            case "[":
                if let end = find("\\]", from: position + 2) {
                    emit(String(chars[(position + 2)..<end]), display: true, next: end + 2)
                    return true
                }
            case "b":
                if scanVerbatim() || scanEnvironment() { return true }
            case "v":
                if scanInlineVerb() { return true }
            case let next where !next.isASCIILetter:
                // \$ \\ \% 等转义，两个字符一起保留。
                output += String(chars[position...(position + 1)])
                position += 2
                return true
            default:
                break
            }
            return false
        }

        mutating func scanVerbatim() -> Bool {
            for name in ["verbatim", "verbatim*", "lstlisting", "lstlisting*", "minted"] {
                let begin = Array("\\begin{\(name)}")
                guard hasPrefix(begin, at: position) else { continue }
                let end = Array("\\end{\(name)}")
                var index = position + begin.count
                while index < chars.count, !hasPrefix(end, at: index) { index += 1 }
                guard index < chars.count else { return false }
                let body = String(chars[(position + begin.count)..<index])
                    .replacing(pattern: "\\A\\[[^\\]\\n]*\\]", with: "")
                    .replacing(pattern: name == "minted" ? "\\A\\{[^}\\n]*\\}" : "(?!)", with: "")
                    .trimmingCharacters(in: .newlines)
                output += "\n\n"
                emitCode("```\n\(body)\n```", next: index + end.count)
                output += "\n\n"
                return true
            }
            return false
        }

        mutating func scanInlineVerb() -> Bool {
            let start = position + 5
            guard hasPrefix(Array("\\verb"), at: position), start < chars.count,
                  !chars[start].isLetter, !chars[start].isWhitespace,
                  let end = chars[(start + 1)...].firstIndex(where: { $0 == chars[start] || $0 == "\n" }),
                  chars[end] == chars[start] else { return false }
            emitCode("`\(String(chars[(start + 1)..<end]))`", next: end + 1)
            return true
        }

        mutating func scanEnvironment() -> Bool {
            let marker = Array("\\begin{")
            guard hasPrefix(marker, at: position) else { return false }
            let nameStart = position + marker.count
            guard let nameEnd = chars[nameStart...].firstIndex(of: "}") else { return false }
            let name = String(chars[nameStart..<nameEnd])
            let baseName = name.replacingOccurrences(of: "*", with: "")
            guard MathScanner.mathEnvironments.contains(baseName) else { return false }

            let begin = Array("\\begin{\(name)}")
            let end = Array("\\end{\(name)}")
            var depth = 0
            var index = position
            while index < chars.count {
                if hasPrefix(begin, at: index) {
                    depth += 1
                    index += begin.count
                } else if hasPrefix(end, at: index) {
                    depth -= 1
                    index += end.count
                    if depth == 0 {
                        let source = String(chars[position..<index])
                        emit(MathScanner.normalizeEnvironment(source, name: baseName),
                             display: baseName != "math", next: index)
                        return true
                    }
                } else {
                    index += 1
                }
            }
            return false
        }

        mutating func scanDollar() -> Bool {
            if position + 1 < chars.count, chars[position + 1] == "$" {
                guard let end = find("$$", from: position + 2), end > position + 2 else {
                    output += "$$"
                    position += 2
                    return true
                }
                emit(String(chars[(position + 2)..<end]), display: true, next: end + 2)
                return true
            }
            var index = position + 1
            while index < chars.count {
                if chars[index] == "\\" {
                    index += 2
                    continue
                }
                if chars[index] == "\n", index + 1 < chars.count, chars[index + 1] == "\n" { return false }
                if chars[index] == "$" {
                    let body = String(chars[(position + 1)..<index])
                    let following = index + 1 < chars.count ? chars[index + 1] : nil
                    guard MathScanner.isInlineMath(body, following: following) else { return false }
                    emit(body, display: false, next: index + 1)
                    return true
                }
                index += 1
            }
            return false
        }

        func hasPrefix(_ marker: [Character], at index: Int) -> Bool {
            index + marker.count <= chars.count && Array(chars[index..<(index + marker.count)]) == marker
        }

        func find(_ marker: String, from start: Int) -> Int? {
            let target = Array(marker)
            var index = start
            while index + target.count <= chars.count {
                if hasPrefix(target, at: index) { return index }
                index += chars[index] == "\\" ? 2 : 1
            }
            return nil
        }
    }

    /// 区分 $x$ 和金额、Shell 变量，例如“$5 和 $10”“$HOME/bin:$PATH”。
    static func isInlineMath(_ body: String, following: Character?) -> Bool {
        let inner = body.trimmed
        if inner.isEmpty { return false }
        if let following, following.isASCIIDigit { return false }
        let outsideText = inner.replacing(pattern: "\\\\(text|mbox|textrm|mathrm|operatorname)\\s*\\{[^{}]*\\}", with: "")
        if outsideText.containsCJK || outsideText.matches(pattern: "[，。；！？]") { return false }
        if inner.contains("\\") { return true }
        // 以下都是不含命令的情况。
        if inner.matches(pattern: "[\"`]") { return false }
        let hasWord = inner.matches(pattern: "[A-Za-z]{2,}")
        if body.first!.isWhitespace || body.last!.isWhitespace {
            let looksLikeMath = inner.count == 1 || (inner.matches(pattern: "[\\^_=<>]") && !hasWord)
            if !looksLikeMath { return false }
        }
        if inner.first!.isASCIIDigit, hasWord { return false }
        // $n$th 是公式，$HOME/bin:$PATH 不是。
        if let following, following.isASCIILetter || following == "_" || following == "{" {
            return !hasWord && inner.matches(pattern: "[A-Za-z0-9)}\\]']$")
        }
        return true
    }

    /// 去掉 KaTeX 不支持的外层环境。
    static func normalizeEnvironment(_ source: String, name: String) -> String {
        let withoutLabels = source.replacing(pattern: "\\\\(label|nonumber|notag)(\\{[^{}]*\\})?", with: "")
        let target: String?
        switch name {
        case "displaymath", "math": target = nil
        case "multline": target = "gathered"
        case "eqnarray", "flalign": target = "aligned"
        default: return withoutLabels
        }
        return withoutLabels.replacingMatches(of: "\\\\(begin|end)\\{\(name)\\*?\\}") { groups in
            target.map { "\\\(groups[1]){\($0)}" } ?? ""
        }
    }

    // MARK: - 没有定界符的公式

    private static let bareCommand = "\\\\(?:" + MathSpeaker.bareMathCommands.joined(separator: "|") + ")(?![A-Za-z])"

    private static func extractBareMath(_ result: inout ScannedText) {
        guard result.text.contains("\\") else { return }
        var maths = result.maths
        let group = "\\{(?:[^{}]|\\{(?:[^{}]|\\{[^{}]*\\})*\\})*\\}"
        let script = "\\s*[_^]\\s*(?:\(group)|\\\\[A-Za-z]+|[A-Za-z0-9])"
        let run = "(?:[A-Za-z0-9]\\s*[_^=]\\s*)?\(bareCommand)(?:\\s*(?:\\[[^\\[\\]]*\\])?\(group))*(?:\(script))*"

        let lines = result.text.components(separatedBy: "\n").map { line -> String in
            guard line.matches(pattern: bareCommand) else { return line }

            let prose = line
                .replacing(pattern: "\\\\[A-Za-z]+", with: " ")
                .replacing(pattern: ScannedText.placeholderPattern, with: " ")
            let isWholeFormula = !line.contains(ScannedText.open) && !line.contains(ScannedText.codeOpen) && !line.containsCJK
                && !prose.matches(pattern: "[A-Za-z]{4,}")
                && !line.matches(pattern: "\\\\(item|section|textbf|textit|emph|begin|end)(?![A-Za-z])")
            if isWholeFormula {
                maths.append(MathItem(latex: line.trimmed, display: true))
                return ScannedText.placeholder(maths.count - 1)
            }
            return line.replacingMatches(of: run) { groups in
                maths.append(MathItem(latex: groups[0].trimmed, display: false))
                return ScannedText.placeholder(maths.count - 1)
            }
        }
        result.text = lines.joined(separator: "\n")
        result.maths = maths
    }
}
