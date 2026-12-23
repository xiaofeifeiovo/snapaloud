import Foundation

/// 一份待朗读或校对的内容：窗口用 markdown + maths 显示，朗读用 segments。
struct ReadingDocument {
    enum Purpose: Equatable {
        case reading
        /// 按排版效果显示，显示不了的 LaTeX 命令原样标出来，不能悄悄丢掉。
        /// markdown 里还包含 TextStyle 标记，只给预览页用。
        case proofreading(isMarkdown: Bool)
    }

    let source: String
    let purpose: Purpose
    let markdown: String
    let maths: [MathItem]

    init(source: String, purpose: Purpose = .reading) {
        self.source = source
        self.purpose = purpose
        let scanned = MathScanner.scan(ReadingDocument.withoutOuterFence(source), isLatex: purpose == .proofreading(isMarkdown: false))
        let cleaned = LatexMarkup.toMarkdown(scanned.text, purpose: purpose)
            .replacing(pattern: "\\n{3,}", with: "\n\n").trimmed
        markdown = scanned.restoringCode(in: cleaned)
        maths = scanned.maths
    }

    func segments(limits: MathSpeaker.Limits = .init()) -> [SpeechSegment] {
        SpeechPlanner(document: self, limits: limits).plan()
    }

    /// 模型有时会把整段结果包在代码块里。
    static func withoutOuterFence(_ text: String) -> String {
        let body = text.trimmed
        guard let regex = try? NSRegularExpression(
                pattern: "\\A```(?:latex|tex|markdown|md)?[ \\t]*\\n([\\s\\S]*?)\\n?```\\z", options: .caseInsensitive),
              let match = regex.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)),
              let range = Range(match.range(at: 1), in: body),
              !body[range].contains("```")
        else { return body }
        return String(body[range]).trimmed
    }
}

enum SpeechSegment: Equatable {
    case speech(text: String, language: SpeechLanguage)
    case pause(seconds: Double)
}

struct SpeechPlanner {
    static let displayPause = 0.6
    /// 千问单次上限是 600 字符，汉字按 2 个算，留出余量。
    static let maxWeight = 500
    /// 前几段逐步加长：第一段短，声音出来得快；后面的段在前一段播完之前就能合成好。
    static let targetWeights = [40, 120, 240, 360]

    let document: ReadingDocument
    let limits: MathSpeaker.Limits

    func plan() -> [SpeechSegment] {
        let fallback = SpeechLanguage.detect(
            document.markdown.replacing(pattern: ScannedText.placeholderPattern, with: "")) ?? .chinese
        var pieces: [SpeechSegment] = []
        for line in Self.logicalLines(document.markdown) {
            pieces += speak(line: line, fallback: fallback)
        }
        return Self.group(pieces)
    }

    // MARK: - 整理成行

    /// 去掉 Markdown 标记，每个返回值是一个应当停顿的单位。
    static func logicalLines(_ markdown: String) -> [String] {
        var lines: [String] = []
        var paragraph: [String] = []
        var inFence = false

        func flush() {
            lines += joinWrapped(paragraph)
            paragraph = []
        }

        for raw in markdown.components(separatedBy: "\n") {
            let line = raw.trimmed
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                flush()
                inFence.toggle()
                continue
            }
            if inFence {
                if !line.isEmpty { lines.append(line) }
                continue
            }
            if line.isEmpty || line.matches(pattern: "^([-*_])(\\s*\\1){2,}$") {
                flush()
                continue
            }
            if line.matches(pattern: "^\\|?\\s*:?-{2,}:?\\s*(\\|\\s*:?-{2,}:?\\s*)*\\|?$") {
                flush()
                continue
            }
            if line.hasPrefix("|") {
                flush()
                let cells = line.replacingOccurrences(of: "\\|", with: "\u{E003}")
                    .split(separator: "|")
                    .map { inline(String($0).replacingOccurrences(of: "\u{E003}", with: "|")).trimmed }
                    .filter { !$0.isEmpty }
                let separator = cells.joined().containsCJK ? "，" : ", "
                if !cells.isEmpty { lines.append(cells.joined(separator: separator)) }
                continue
            }
            var body = line.replacing(pattern: "^(>\\s*)+", with: "")
            let isBlock = body.matches(pattern: "^(#{1,6}\\s|[-*+]\\s|\\d{1,3}[.)]\\s)")
            body = body
                .replacing(pattern: "^#{1,6}\\s+|\\s+#+$", with: "")
                .replacing(pattern: "^[-*+]\\s+(\\[[ xX]\\]\\s+)?", with: "")
                .replacing(pattern: "^(\\d{1,3})[.)]\\s+", with: body.containsCJK ? "$1，" : "$1, ")
            body = inline(body).trimmed
            if body.isEmpty { continue }
            if isBlock {
                flush()
                // 列表项和标题也可能换行，后续的普通行会接在它后面。
                paragraph = [body]
                if line.hasPrefix("#") { flush() }
            } else {
                paragraph.append(body)
            }
        }
        flush()
        return lines
    }

    /// 从 PDF 或网页复制的文字常在句子中间硬换行，接回去再读。
    static func joinWrapped(_ lines: [String]) -> [String] {
        guard var current = lines.first else { return [] }
        let longest = lines.map(\.count).max() ?? 0
        var result: [String] = []
        for index in lines.indices.dropFirst() {
            let previous = lines[index - 1]
            let next = lines[index]
            let endsSentence = previous.matches(pattern: "[。！？；：.!?;:…][”’」』）)\"']*$")
            let isWrapped = !endsSentence && longest >= 20 && Double(previous.count) >= Double(longest) * 0.6
            if isWrapped {
                if previous.matches(pattern: "[A-Za-z]-$"), next.first?.isLowercase == true {
                    current = String(current.dropLast()) + next
                } else {
                    let needsSpace = !(current.last?.isCJK ?? false) || !(next.first?.isCJK ?? false)
                    current += (needsSpace ? " " : "") + next
                }
            } else {
                result.append(current)
                current = next
            }
        }
        return result + [current]
    }

    static func inline(_ text: String) -> String {
        let link = text.containsCJK ? "链接" : "link"
        return text
            .replacing(pattern: "!\\[([^\\]]*)\\]\\([^)]*\\)", with: "$1")
            .replacing(pattern: "\\[([^\\]]+)\\]\\([^)]*\\)", with: "$1")
            .replacing(pattern: "<?https?://[A-Za-z0-9\\-._~:/?#\\[\\]@!$&'()*+,;=%]+>?", with: link)
            .replacing(pattern: "(?i)<br\\s*/?>", with: "，")
            .replacing(pattern: "</?[a-zA-Z][^<>]*>", with: "")
            .replacing(pattern: "(`+)(.+?)\\1", with: "$2")
            .replacing(pattern: "(?<!\\\\)(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1", with: "$2")
            .replacing(pattern: "~~(?=\\S)(.+?)(?<=\\S)~~", with: "$1")
            .replacing(pattern: "(?<![A-Za-z0-9*\\\\])\\*(?=\\S)([^*]+?)(?<=\\S)\\*(?![A-Za-z0-9*])", with: "$1")
            .replacing(pattern: "(?<![A-Za-z0-9_\\\\])_(?=\\S)([^_]+?)(?<=\\S)_(?![A-Za-z0-9_])", with: "$1")
            .replacing(pattern: "\\\\([!-/:-@\\[-`{-~])", with: "$1")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    // MARK: - 公式和断句

    private func speak(line: String, fallback: SpeechLanguage) -> [SpeechSegment] {
        let prose = line.replacing(pattern: ScannedText.placeholderPattern, with: "")
        let language = SpeechLanguage.detect(prose) ?? fallback
        let comma = language == .chinese ? "，" : ", "
        let period = language == .chinese ? "。" : ". "
        let breakMark = "\u{E004}"

        let substituted = line.replacingMatches(of: ScannedText.placeholderPattern) { groups in
            guard let index = Int(groups[1]), document.maths.indices.contains(index) else { return "" }
            let item = document.maths[index]
            if let spoken = MathSpeaker.speak(item.latex, language: language, limits: limits) {
                return item.display ? "\(comma)\(spoken)\(comma)" : " \(spoken) "
            }
            return item.display ? breakMark : comma
        }

        var result: [SpeechSegment] = []
        let chunks = substituted.components(separatedBy: breakMark)
        for (index, chunk) in chunks.enumerated() {
            if index > 0 { result.append(.pause(seconds: Self.displayPause)) }
            var text = Self.tidy(chunk)
            guard text.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
            if !text.matches(pattern: "[。！？；：.!?;:…][”’」』）)\"']*$") {
                text = text.replacing(pattern: "[，,、\\s]+$", with: "") + period.trimmed
            }
            for sentence in Self.sentences(in: text) {
                for part in Self.splitLong(sentence) {
                    result.append(.speech(text: part, language: language))
                }
            }
        }
        return result
    }

    static func tidy(_ text: String) -> String {
        text
            .replacing(pattern: "\\s+", with: " ")
            .replacing(pattern: "\\s*([，。！？；：、（）])\\s*", with: "$1")
            .replacing(pattern: "\\s+([,.!?;:])(?=\\s|$)", with: "$1")
            .replacing(pattern: "[，,、](?:\\s*[，,、])+", with: text.containsCJK ? "，" : ",")
            .replacing(pattern: "[，,、]\\s*([。！？；：.!?;:])(?!\\d)", with: "$1")
            .replacing(pattern: "([。！？；：])[，,、]+", with: "$1")
            .replacing(pattern: "^[\\s，,、。；;：:.]+", with: "")
            .trimmed
    }

    static func sentences(in text: String) -> [String] {
        let chars = Array(text)
        let closers: Set<Character> = ["”", "’", "」", "』", "）", ")", "\"", "'"]
        var result: [String] = []
        var current = ""
        var index = 0
        while index < chars.count {
            let char = chars[index]
            current.append(char)
            index += 1
            var isEnd = "。！？；".contains(char)
            if "!?.".contains(char) {
                let next = index < chars.count ? chars[index] : " "
                isEnd = next.isWhitespace || (char != "." && next.isCJK)
                if char == ".", isEnd {
                    isEnd = !current.matches(
                        pattern: "(?:\\b(?:Mr|Mrs|Ms|Dr|Prof|Sr|Jr|vs|etc|Inc|Ltd|Corp|Fig|Eq|Sec|No|al|e\\.g|i\\.e)|\\b[A-Z])\\.$")
                }
            }
            guard isEnd else { continue }
            while index < chars.count, closers.contains(chars[index]) || "。！？!?".contains(chars[index]) {
                current.append(chars[index])
                index += 1
            }
            if !current.trimmed.isEmpty { result.append(current.trimmed) }
            current = ""
        }
        if !current.trimmed.isEmpty { result.append(current.trimmed) }
        return result
    }

    static func weight(_ text: String) -> Int {
        text.reduce(0) { $0 + ($1.unicodeScalars.contains { $0.value >= 0x2E80 } ? 2 : 1) }
    }

    static func splitLong(_ sentence: String) -> [String] {
        guard weight(sentence) > maxWeight else { return [sentence] }
        var result: [String] = []
        var current: [Character] = []
        var currentWeight = 0
        var lastBreak = 0
        for char in sentence {
            current.append(char)
            currentWeight += weight(String(char))
            if "，、,;：: ".contains(char) { lastBreak = current.count }
            if currentWeight >= maxWeight {
                let cut = lastBreak > 0 ? lastBreak : current.count
                result.append(String(current[..<cut]).trimmed)
                current = Array(current[cut...])
                currentWeight = weight(String(current))
                lastBreak = 0
            }
        }
        result.append(String(current).trimmed)
        return result.filter { !$0.isEmpty }
    }

    /// 相邻的同语种句子合并成段。
    static func group(_ pieces: [SpeechSegment]) -> [SpeechSegment] {
        var result: [SpeechSegment] = []
        var speechCount = 0
        for piece in pieces {
            switch piece {
            case .pause:
                // 开头的停顿没有意义，连续的停顿只留一个。
                if case .speech? = result.last { result.append(piece) }
            case .speech(let text, let language):
                let target = targetWeights[min(max(speechCount - 1, 0), targetWeights.count - 1)]
                if case .speech(let previous, language)? = result.last,
                   weight(previous) < target,
                   weight(previous) + weight(text) + 1 <= maxWeight {
                    let separator = previous.last?.isASCII == true ? " " : ""
                    result[result.count - 1] = .speech(text: previous + separator + text, language: language)
                } else {
                    result.append(piece)
                    speechCount += 1
                }
            }
        }
        if case .pause? = result.last { result.removeLast() }
        return result
    }
}
