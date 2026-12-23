import Foundation

/// 把短公式转成口语。遇到不认识的写法或结果太长时返回 nil，由调用方换成停顿。
enum MathSpeaker {
    struct Limits: Equatable {
        var chineseCharacters = 15
        var englishWords = 10
    }

    static func speak(_ latex: String, language: SpeechLanguage, limits: Limits = Limits()) -> String? {
        guard let tokens = try? MathTokenizer.tokenize(latex), !tokens.isEmpty else { return nil }
        var parser = MathParser(tokens: tokens, chinese: language == .chinese)
        guard let spoken = try? parser.parseAll(), !spoken.isEmpty else { return nil }
        let limit = language == .chinese ? limits.chineseCharacters : limits.englishWords
        return length(of: spoken, language: language) <= limit ? spoken : nil
    }

    /// 中文按字数算，连续的字母或数字算一个字；英文按词数算。
    static func length(of spoken: String, language: SpeechLanguage) -> Int {
        var count = 0
        var inWord = false
        for char in spoken {
            if char.isCJK {
                count += 1
                inWord = false
            } else if char.isLetter || char.isNumber || (inWord && (char == "." || char == "-" || char == "'")) {
                if !inWord { count += 1 }
                inWord = true
            } else {
                inWord = false
            }
        }
        return count
    }

    /// 没有 $ 定界符时，用来判断一行文字里是否有公式。
    static let bareMathCommands: [String] = {
        let structural = ["frac", "dfrac", "tfrac", "sqrt", "binom", "left", "right", "mathbb", "mathbf",
                          "mathcal", "mathrm", "boldsymbol", "operatorname", "sum", "prod", "int", "iint",
                          "oint", "lim", "infty", "partial", "nabla", "ldots", "cdots"]
        return structural + Array(MathWords.greek.keys) + Array(MathWords.operators.keys)
            + Array(MathWords.functions.keys) + Array(MathWords.accents.keys)
    }()
}

// MARK: - 词表

enum MathWords {
    typealias Pair = (zh: String, en: String)

    static let greek: [String: Pair] = [
        "alpha": ("阿尔法", "alpha"), "beta": ("贝塔", "beta"), "gamma": ("伽马", "gamma"),
        "delta": ("德尔塔", "delta"), "epsilon": ("艾普西隆", "epsilon"),
        "varepsilon": ("艾普西隆", "epsilon"), "zeta": ("泽塔", "zeta"), "eta": ("伊塔", "eta"),
        "theta": ("西塔", "theta"), "vartheta": ("西塔", "theta"), "iota": ("约塔", "iota"),
        "kappa": ("卡帕", "kappa"), "lambda": ("拉姆达", "lambda"), "mu": ("缪", "mu"),
        "nu": ("纽", "nu"), "xi": ("克西", "xi"), "pi": ("派", "pi"), "rho": ("柔", "rho"),
        "sigma": ("西格玛", "sigma"), "tau": ("陶", "tau"), "upsilon": ("宇普西隆", "upsilon"),
        "phi": ("斐", "phi"), "varphi": ("斐", "phi"), "chi": ("卡伊", "chi"), "psi": ("普西", "psi"),
        "omega": ("欧米伽", "omega"),
        "Gamma": ("伽马", "gamma"), "Delta": ("德尔塔", "delta"), "Theta": ("西塔", "theta"),
        "Lambda": ("拉姆达", "lambda"), "Xi": ("克西", "xi"), "Pi": ("派", "pi"),
        "Sigma": ("西格玛", "sigma"), "Phi": ("斐", "phi"), "Psi": ("普西", "psi"),
        "Omega": ("欧米伽", "omega"),
    ]

    static let operators: [String: Pair] = [
        "times": ("乘", "times"), "cdot": ("乘", "times"), "ast": ("乘", "times"),
        "div": ("除以", "divided by"),
        "neq": ("不等于", "is not equal to"), "ne": ("不等于", "is not equal to"),
        "leq": ("小于等于", "is at most"), "le": ("小于等于", "is at most"),
        "leqslant": ("小于等于", "is at most"),
        "geq": ("大于等于", "is at least"), "ge": ("大于等于", "is at least"),
        "geqslant": ("大于等于", "is at least"),
        "ll": ("远小于", "is much less than"), "gg": ("远大于", "is much greater than"),
        "approx": ("约等于", "is approximately"), "equiv": ("恒等于", "is equivalent to"),
        "propto": ("正比于", "is proportional to"),
        "in": ("属于", "is in"), "notin": ("不属于", "is not in"),
        "subset": ("包含于", "is a subset of"), "subseteq": ("包含于", "is a subset of"),
        "supset": ("包含", "contains"), "supseteq": ("包含", "contains"),
        "cup": ("并", "union"), "cap": ("交", "intersect"),
        "Rightarrow": ("推出", "implies"), "implies": ("推出", "implies"),
        "Leftrightarrow": ("等价于", "if and only if"), "iff": ("等价于", "if and only if"),
        "land": ("且", "and"), "wedge": ("且", "and"), "lor": ("或", "or"), "vee": ("或", "or"),
        "perp": ("垂直于", "is perpendicular to"), "parallel": ("平行于", "is parallel to"),
        "to": ("趋于", "goes to"), "rightarrow": ("趋于", "goes to"),
        "coloneqq": ("定义为", "is defined as"), "circ": ("复合", "composed with"),
    ]

    static let functions: [String: Pair] = [
        "sin": ("sine", "sine"), "cos": ("cosine", "cosine"), "tan": ("tangent", "tangent"),
        "cot": ("cotangent", "cotangent"), "sec": ("secant", "secant"), "csc": ("cosecant", "cosecant"),
        "arcsin": ("arc sine", "arc sine"), "arccos": ("arc cosine", "arc cosine"),
        "arctan": ("arc tangent", "arc tangent"), "sinh": ("双曲 sine", "hyperbolic sine"),
        "cosh": ("双曲 cosine", "hyperbolic cosine"), "tanh": ("双曲 tangent", "hyperbolic tangent"),
        "log": ("log", "log"), "ln": ("L N", "natural log of"), "lg": ("L G", "log"),
        "exp": ("exp", "exp"), "det": ("行列式", "determinant of"), "dim": ("维数", "dimension of"),
        "ker": ("核", "kernel of"), "deg": ("度数", "degree of"), "gcd": ("最大公约数", "G C D of"),
    ]

    static let accents: [String: Pair] = [
        "hat": ("帽", "hat"), "widehat": ("帽", "hat"), "bar": ("拔", "bar"), "overline": ("拔", "bar"),
        "tilde": ("波浪", "tilde"), "widetilde": ("波浪", "tilde"), "dot": ("点", "dot"),
        "ddot": ("两点", "double dot"), "vec": ("向量", "vector"), "overrightarrow": ("向量", "vector"),
    ]

    static let constants: [String: Pair] = [
        "infty": ("无穷", "infinity"), "partial": ("偏", "partial"), "nabla": ("梯度", "nabla"),
        "emptyset": ("空集", "the empty set"), "varnothing": ("空集", "the empty set"),
        "forall": ("任意", "for all"), "exists": ("存在", "there exists"),
        "ell": ("L", "L"), "hbar": ("h 拔", "h bar"), "degree": ("度", "degrees"),
        "neg": ("非", "not"), "lnot": ("非", "not"),
    ]

    static let fonts: Set<String> = [
        "mathrm", "mathbf", "mathit", "mathsf", "mathtt", "mathcal", "mathfrak", "mathscr",
        "boldsymbol", "bm", "pmb", "boxed",
    ]
    static let textCommands: Set<String> = ["text", "mbox", "textrm", "textbf", "textit", "operatorname"]

    static let unicode: [Character: String] = [
        "≤": "le", "≥": "ge", "≠": "ne", "≈": "approx", "≡": "equiv", "×": "times", "·": "cdot",
        "÷": "div", "±": "pm", "∞": "infty", "∈": "in", "∉": "notin", "→": "to", "⇒": "Rightarrow",
        "∂": "partial", "∇": "nabla", "∑": "sum", "∏": "prod", "∫": "int", "√": "sqrt", "∪": "cup",
        "∩": "cap", "∀": "forall", "∃": "exists", "∅": "emptyset", "°": "degree", "−": "-", "…": "ldots",
        "α": "alpha", "β": "beta", "γ": "gamma", "δ": "delta", "ε": "epsilon", "θ": "theta",
        "λ": "lambda", "μ": "mu", "π": "pi", "ρ": "rho", "σ": "sigma", "τ": "tau", "φ": "phi",
        "ω": "omega", "Δ": "Delta", "Σ": "Sigma", "Ω": "Omega",
    ]
}

// MARK: - 词法

private struct Unsupported: Error {}

private enum MathToken: Equatable {
    case command(String)
    case char(Character)
    case open
    case close
    case superscript
    case `subscript`
    case text(String)
}

private enum MathTokenizer {
    static let ignored: Set<String> = [
        "left", "right", "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "biggl", "biggr",
        "displaystyle", "textstyle", "scriptstyle", "limits", "nolimits", "quad", "qquad", "mathstrut",
        "middle", "colon",
    ]
    static let aliases: [String: MathToken] = [
        "lvert": .char("|"), "rvert": .char("|"), "vert": .char("|"), "mid": .char("|"),
        "lVert": .command("|"), "rVert": .command("|"), "Vert": .command("|"),
        "lbrack": .char("["), "rbrack": .char("]"), "lbrace": .command("{"), "rbrace": .command("}"),
        "prime": .char("'"), "dots": .command("ldots"), "cdots": .command("ldots"),
        "dotsc": .command("ldots"), "lt": .char("<"), "gt": .char(">"), "star": .char("*"),
    ]

    static func tokenize(_ latex: String) throws -> [MathToken] {
        let chars = Array(latex)
        var tokens: [MathToken] = []
        var index = 0
        while index < chars.count {
            let char = chars[index]
            index += 1
            switch char {
            case _ where char.isWhitespace, "~": continue
            case "{": tokens.append(.open)
            case "}": tokens.append(.close)
            case "^": tokens.append(.superscript)
            case "_": tokens.append(.subscript)
            case "&", "#", "$": throw Unsupported()
            case "%": tokens.append(.command("%"))
            case "\\":
                guard index < chars.count else { throw Unsupported() }
                let next = chars[index]
                guard next.isASCIILetter else {
                    index += 1
                    switch next {
                    case ",", ";", ":", "!", " ", "\n": continue
                    case "{", "}", "|", "%": tokens.append(.command(String(next)))
                    default: throw Unsupported() // 包括换行符 \\，多行公式不读
                    }
                    continue
                }
                var name = ""
                while index < chars.count, chars[index].isASCIILetter {
                    name.append(chars[index])
                    index += 1
                }
                if MathWords.textCommands.contains(name) {
                    tokens.append(.text(try readText(chars, &index)))
                } else if name == "tag" || name == "label" {
                    _ = try readText(chars, &index)
                } else if name == "colon" {
                    tokens.append(.char(":"))
                } else if ignored.contains(name) {
                    // \left. 和 \right. 里的点只是占位。
                    if name == "left" || name == "right", index < chars.count, chars[index] == "." { index += 1 }
                } else {
                    tokens.append(aliases[name] ?? .command(name))
                }
            default:
                if let name = MathWords.unicode[char] {
                    tokens.append(name == "-" ? .char("-") : .command(name))
                } else if char.isCJK {
                    var run = String(char)
                    while index < chars.count, chars[index].isCJK {
                        run.append(chars[index])
                        index += 1
                    }
                    tokens.append(.text(run))
                } else {
                    tokens.append(.char(char))
                }
            }
        }
        return tokens
    }

    private static func readText(_ chars: [Character], _ index: inout Int) throws -> String {
        while index < chars.count, chars[index].isWhitespace || chars[index] == "*" { index += 1 }
        guard index < chars.count, chars[index] == "{" else { throw Unsupported() }
        index += 1
        var content = ""
        while index < chars.count, chars[index] != "}" {
            if "{\\$".contains(chars[index]) { throw Unsupported() }
            content.append(chars[index])
            index += 1
        }
        index += 1
        return content.trimmed
    }
}

// MARK: - 语法

/// 朗读没有括号可看，所以含义不同的公式必须读得不同：
/// - 根号、绝对值、括号等内容复杂时，用“根号下”“括号”开头；
/// - 这类内容没有明确的结尾（isOpen），后面还有东西时用逗号停顿来收尾；
/// - 两层以上都没有结尾时，一个停顿分不清收到哪一层，直接放弃，换成停顿。
/// Tests/ReviewTests.swift 会枚举小公式，检查有没有读法相同而数值不同的。
private struct MathParser {
    let tokens: [MathToken]
    let chinese: Bool
    var position = 0

    private struct Phrase {
        var text = ""
        var atoms: [Atom] = []
        var hasOperator = false
        /// 只有开头的正负号，例如 -1。
        var isSigned = false
        var isList = false
        var depth = 0

        /// 单个符号，可以带简单下标。
        var isSingle: Bool { atoms.count == 1 && atoms[0].isSingle && !hasOperator && !isList && !isSigned }
        var isSignedSingle: Bool { atoms.count == 1 && atoms[0].isSingle && !hasOperator && !isList && isSigned }
        /// 没有运算符，也没有未收尾的部分。
        var isPlain: Bool { !hasOperator && !isList && depth == 0 && !atoms.contains { $0.kind == .fraction } }
    }

    private struct Atom {
        enum Kind { case plain, functionLetter, blackboard, function, wrapped, prefix, fraction, longFraction }
        var text: String
        var kind = Kind.plain
        var isSingle = false
        var isOpen = false
        var depth = 0

        static func single(_ text: String, kind: Kind = .plain) -> Atom { Atom(text: text, kind: kind, isSingle: true) }
        static func open(_ text: String, inside phrase: Phrase, kind: Kind = .prefix) -> Atom {
            Atom(text: text, kind: kind, isOpen: true, depth: phrase.depth + 1)
        }
    }

    init(tokens: [MathToken], chinese: Bool) {
        self.tokens = tokens
        self.chinese = chinese
    }

    mutating func parseAll() throws -> String {
        let phrase = try sequence { _ in false }
        guard position == tokens.count else { throw Unsupported() }
        return phrase.text.trimmingCharacters(in: CharacterSet(charactersIn: " ，,"))
    }

    // MARK: 工具

    private func say(_ zh: String, _ en: String) -> String { chinese ? zh : en }
    private func say(_ pair: MathWords.Pair) -> String { chinese ? pair.zh : pair.en }
    private var current: MathToken? { position < tokens.count ? tokens[position] : nil }
    private var following: MathToken? { position + 1 < tokens.count ? tokens[position + 1] : nil }

    private func join(_ words: [String]) -> String {
        words.filter { !$0.isEmpty }.joined(separator: " ")
            .replacing(pattern: "\\s+([，,])", with: "$1")
            .replacing(pattern: "，\\s+", with: "，")
    }

    /// 取一个参数的原始记号：{...} 整组，或单个记号。
    private mutating func argument() throws -> [MathToken] {
        guard let token = current else { throw Unsupported() }
        position += 1
        guard token == .open else {
            if token == .close || token == .superscript || token == .subscript { throw Unsupported() }
            // x^\frac12 这类不带括号的嵌套少见，不处理。
            if case .command(let name) = token, name == "frac" || name == "sqrt" { throw Unsupported() }
            if case .command(let name) = token, MathWords.fonts.contains(name) || name == "mathbb" {
                return try argument()
            }
            return [token]
        }
        var depth = 1
        var result: [MathToken] = []
        while let next = current {
            position += 1
            if next == .open { depth += 1 }
            if next == .close {
                depth -= 1
                if depth == 0 { return result }
            }
            result.append(next)
        }
        throw Unsupported()
    }

    private func phrase(_ tokens: [MathToken]) throws -> Phrase {
        var parser = MathParser(tokens: tokens, chinese: chinese)
        let result = try parser.sequence { _ in false }
        guard parser.position == tokens.count, !result.text.isEmpty else { throw Unsupported() }
        return result
    }

    private func single(_ tokens: [MathToken]) throws -> String {
        let result = try phrase(tokens)
        guard result.isSingle else { throw Unsupported() }
        return result.text
    }

    // MARK: 序列

    private mutating func sequence(until stop: (MathToken) -> Bool) throws -> Phrase {
        var words: [String] = []
        var result = Phrase()
        var afterOperand = false
        var previous: Atom?

        /// 前一项没有明确结尾时，用停顿收尾。
        func closePrevious() throws {
            guard let last = previous, last.isOpen else { return }
            guard last.depth < 2 else { throw Unsupported() }
            words.append(say("，", ","))
        }

        while let token = current, !stop(token) {
            switch token {
            case .char(","), .char(";"), .char("，"), .char("；"):
                position += 1
                words.append(say("，", ","))
                result.isList = true
                afterOperand = false
                previous = nil
                continue
            case .char("."), .char("。"):
                position += 1
                guard current == nil else { throw Unsupported() }
                continue
            case .command("ldots"):
                try closePrevious()
                position += 1
                words.append(current == nil ? say("等等", "and so on") : say("一直到", "up to"))
                result.isList = true
                afterOperand = true
                previous = nil
                continue
            case .char("!"):
                guard let last = previous, last.isSingle || last.kind == .wrapped else { throw Unsupported() }
                position += 1
                words.append(say("的阶乘", "factorial"))
                previous = Atom(text: "")
                result.atoms[result.atoms.count - 1].isSingle = false
                continue
            case .char("|") where afterOperand && !hasClosingBar():
                try closePrevious()
                position += 1
                words.append(say("给定", "given"))
                result.isList = true
                afterOperand = false
                previous = nil
                continue
            default:
                break
            }
            let isSign = !afterOperand && (token == .char("-") || token == .char("+") || token == .command("pm"))
            if let word = try binaryOperator(token, afterOperand: afterOperand) {
                try closePrevious()
                words.append(word)
                if isSign, words.count == 1 { result.isSigned = true } else { result.hasOperator = true }
                afterOperand = false
                previous = nil
                continue
            }
            let isCall = previous?.kind == .functionLetter || previous?.kind == .function
            let before = previous
            let base = try atom(isCall: isCall, functionLetter: previous?.kind == .functionLetter, afterOperand: afterOperand)
            let complete = try scripts(on: base)
            if let before {
                try closePrevious()
                let clash = before.text.last?.isNumber == true && complete.text.first?.isNumber == true
                let fractionClash = !isCall && (chinese ? complete.kind == .fraction || complete.kind == .longFraction
                                                        : before.kind == .fraction)
                if clash || fractionClash { words.append(say("乘", "times")) }
            }
            words.append(complete.text)
            result.atoms.append(complete)
            result.depth = max(result.depth, complete.depth)
            previous = complete
            afterOperand = true
        }
        result.text = join(words)
        return result
    }

    private func hasClosingBar() -> Bool {
        var depth = 0
        for token in tokens[(position + 1)...] {
            switch token {
            case .open, .char("("), .char("["): depth += 1
            case .close, .char(")"), .char("]"):
                depth -= 1
                if depth < 0 { return false }
            case .char("|") where depth == 0: return true
            default: break
            }
        }
        return false
    }

    private mutating func binaryOperator(_ token: MathToken, afterOperand: Bool) throws -> String? {
        switch token {
        case .char("+"):
            position += 1
            return afterOperand ? say("加", "plus") : say("正", "positive")
        case .char("-"):
            position += 1
            return afterOperand ? say("减", "minus") : say("负", "negative")
        case .command("pm"):
            position += 1
            return afterOperand ? say("加减", "plus or minus") : say("正负", "plus or minus")
        case .char("="):
            position += 1
            return say("等于", "equals")
        case .char("<"):
            position += 1
            return say("小于", "is less than")
        case .char(">"):
            position += 1
            return say("大于", "is greater than")
        case .char("*"):
            position += 1
            return say("乘", "times")
        case .char("/"):
            position += 1
            return say("除以", "over")
        case .char(":"):
            position += 1
            if current == .char("=") {
                position += 1
                return say("定义为", "is defined as")
            }
            return say("，", ",")
        case .command(let name) where name == "to" || name == "rightarrow":
            position += 1
            // f: X → Y 是映射，x → 0 是极限。
            if tokens.contains(.char(":")) { return say("到", "to") }
            return say(MathWords.operators[name]!)
        case .command(let name):
            guard let pair = MathWords.operators[name] else { return nil }
            position += 1
            return say(pair)
        default:
            return nil
        }
    }

    // MARK: 单项

    private mutating func atom(isCall: Bool, functionLetter: Bool, afterOperand: Bool) throws -> Atom {
        guard let token = current else { throw Unsupported() }
        position += 1
        switch token {
        case .text(let text):
            guard !text.isEmpty else { throw Unsupported() }
            return .single(text)
        case .open:
            position -= 1
            let content = try phrase(try argument())
            return content.isSingle ? .single(content.text) : group(content, afterOperand: afterOperand)
        case .char("("), .char("["):
            return try bracketed(opening: token, isCall: isCall, functionLetter: functionLetter, afterOperand: afterOperand)
        case .char("|"):
            return try enclosed(by: .char("|"), zh: "绝对值", en: "absolute value")
        case .command("|"):
            return try enclosed(by: .command("|"), zh: "范数", en: "norm")
        case .command("{"):
            let inner = try sequence { $0 == .command("}") || $0 == .char("|") || $0 == .char(":") }
            guard current == .command("}"), !inner.text.isEmpty else { throw Unsupported() }
            position += 1
            return .open(say("集合 \(inner.text)", "the set \(inner.text)"), inside: inner)
        case .char(let char):
            if char.isASCIIDigit { return number(startingWith: char) }
            guard char.isASCIILetter else { throw Unsupported() }
            return .single(String(char), kind: "fghFGHPOLpq".contains(char) ? .functionLetter : .plain)
        case .command(let name):
            return try command(name)
        case .close, .superscript, .subscript:
            throw Unsupported()
        }
    }

    private mutating func number(startingWith digit: Character) -> Atom {
        var text = String(digit)
        while case .char(let next)? = current {
            if next.isASCIIDigit {
                text.append(next)
            } else if next == ".", case .char(let digit)? = following, digit.isASCIIDigit {
                text.append(".")
            } else {
                break
            }
            position += 1
        }
        if current == .command("%") {
            position += 1
            text += "%"
        }
        return .single(text)
    }

    private mutating func enclosed(by bar: MathToken, zh: String, en: String) throws -> Atom {
        let inner = try sequence { $0 == bar }
        guard current == bar, !inner.text.isEmpty else { throw Unsupported() }
        position += 1
        if inner.isSingle {
            return chinese ? Atom(text: "\(inner.text) 的\(zh)") : Atom(text: "the \(en) of \(inner.text)", kind: .prefix)
        }
        return .open(say("\(zh) \(inner.text)", "the \(en) of the quantity \(inner.text)"), inside: inner)
    }

    private var isFollowedByPostfix: Bool { current == .superscript || current == .char("!") }

    /// 后面跟乘方或阶乘时，前后都要读出括号。
    private func wrapped(_ text: String) -> Atom {
        Atom(text: say("括号 \(text) 括号", "the quantity \(text),"), kind: .wrapped)
    }

    private func group(_ content: Phrase, afterOperand: Bool) -> Atom {
        if isFollowedByPostfix { return wrapped(content.text) }
        return .open(say("括号 \(content.text)", (afterOperand ? "times " : "") + "the quantity \(content.text)"), inside: content)
    }

    private mutating func bracketed(opening: MathToken, isCall: Bool, functionLetter: Bool, afterOperand: Bool) throws -> Atom {
        let start = position
        let inner = try sequence { $0 == .char(")") || $0 == .char("]") }
        guard let closing = current, !inner.text.isEmpty else { throw Unsupported() }
        position += 1

        let leftClosed = opening == .char("[")
        let rightClosed = closing == .char("]")
        let parts = tokens[start..<(position - 1)].split(separator: .char(","))
        if leftClosed || rightClosed, parts.count == 2, !afterOperand {
            let lower = try phrase(Array(parts[0]))
            let upper = try phrase(Array(parts[1]))
            guard lower.depth == 0, upper.depth == 0 else { throw Unsupported() }
            let name = leftClosed && rightClosed ? "闭区间" : leftClosed ? "左闭右开区间" : "左开右闭区间"
            return .open(say("\(name) \(lower.text) 到 \(upper.text)", "the interval from \(lower.text) to \(upper.text)"),
                         inside: inner)
        }
        guard leftClosed == rightClosed else { throw Unsupported() }

        if isCall {
            let of = chinese ? "" : functionLetter || !inner.isSingle ? "of " : ""
            let isSimple = inner.isSingle || inner.isSignedSingle
            if isFollowedByPostfix {
                let quantity = isSimple ? "" : "the quantity "
                return Atom(text: say("括号 \(inner.text) 括号", "\(of)\(quantity)\(inner.text), all"), kind: .wrapped)
            }
            if isSimple { return Atom(text: of + inner.text) }
            if inner.isList, !inner.hasOperator { return .open(of + inner.text, inside: inner) }
            return .open(say("括号 \(inner.text)", "\(of)the quantity \(inner.text)"), inside: inner)
        }
        if inner.isSingle { return .single(inner.text) }
        if inner.isList, !inner.hasOperator, !afterOperand, !isFollowedByPostfix { return .open(inner.text, inside: inner) }
        return group(inner, afterOperand: afterOperand)
    }

    private mutating func command(_ name: String) throws -> Atom {
        if let pair = MathWords.greek[name] { return .single(say(pair)) }
        if let pair = MathWords.functions[name] { return Atom(text: say(pair), kind: .function) }
        if let pair = MathWords.constants[name] { return .single(say(pair)) }
        if let pair = MathWords.accents[name] {
            let isVector = name == "vec" || name == "overrightarrow"
            let content = try argument()
            // 向量 AB、线段 AB 这类由大写字母组成的名称。
            let label = Self.letters(content).flatMap { $0.count > 1 && $0.allSatisfy(\.isUppercase) ? $0 : nil }
            let text = try label ?? single(content)
            return .single(isVector ? "\(say(pair)) \(text)" : "\(text) \(say(pair))")
        }
        if MathWords.fonts.contains(name) {
            let content = try argument()
            if let word = Self.letters(content), word.count > 1 { return .single(word) }
            let inner = try phrase(content)
            return inner.isSingle ? .single(inner.text) : group(inner, afterOperand: false)
        }
        switch name {
        case "mathbb":
            return .single(try single(try argument()), kind: .blackboard)
        case "frac", "dfrac", "tfrac", "cfrac":
            return try fraction()
        case "sqrt":
            var index: String?
            if current == .char("[") {
                position += 1
                let content = try sequence { $0 == .char("]") }
                guard current == .char("]"), content.isSingle else { throw Unsupported() }
                position += 1
                index = content.text
            }
            let radicand = try phrase(try argument())
            let zh = index.map { "\($0) 次根号" } ?? "根号"
            let en = index.map { $0 == "3" ? "the cube root of" : "the \($0) root of" } ?? "the square root of"
            if radicand.isSingle || radicand.isSignedSingle {
                return Atom(text: say("\(zh) \(radicand.text)", "\(en) \(radicand.text)"), kind: .prefix)
            }
            return .open(say("\(zh)下 \(radicand.text)", "\(en) the quantity \(radicand.text)"), inside: radicand)
        case "binom", "dbinom", "tbinom":
            let upper = try single(try argument())
            let lower = try single(try argument())
            return Atom(text: say("\(upper) 选 \(lower)", "\(upper) choose \(lower)"), kind: .prefix)
        case "sum":
            return try bigOperator(zh: "求和", en: "sum")
        case "prod":
            return try bigOperator(zh: "求积", en: "product")
        case "int":
            let (lower, upper) = try bounds()
            switch (lower, upper) {
            case (nil, nil): return Atom(text: say("积分", "the integral of"), kind: .prefix)
            case (let lower?, let upper?):
                let from = try bound(lower)
                let to = try bound(upper)
                return Atom(text: say("从 \(from) 到 \(to) 积分", "the integral from \(from) to \(to) of"), kind: .prefix)
            default: throw Unsupported()
            }
        case "lim":
            let (lower, upper) = try bounds()
            guard let lower, upper == nil else { throw Unsupported() }
            let target = try bound(lower)
            return Atom(text: say("\(target) 的极限", "the limit as \(target) of"), kind: .prefix)
        case "max", "min":
            let (lower, upper) = try bounds()
            guard upper == nil else { throw Unsupported() }
            let zh = name == "max" ? "最大值" : "最小值"
            guard let lower else { return Atom(text: say(zh, name), kind: .function) }
            let variable = try bound(lower)
            return Atom(text: say("对 \(variable) 取\(zh)", "the \(name) over \(variable) of"), kind: .prefix)
        default:
            throw Unsupported()
        }
    }

    private static func letters(_ tokens: [MathToken]) -> String? {
        var word = ""
        for token in tokens {
            guard case .char(let char) = token, char.isASCIILetter else { return nil }
            word.append(char)
        }
        return word.isEmpty ? nil : word
    }

    private mutating func fraction() throws -> Atom {
        let numerator = try argument()
        let denominator = try argument()
        // dy/dx 和偏导按“dy dx”的习惯读。
        func isDifferential(_ tokens: [MathToken]) -> Bool {
            tokens.first == .command("partial") || (tokens.first == .char("d") && tokens.count <= 2)
        }
        let upper = try phrase(numerator)
        let lower = try phrase(denominator)
        if isDifferential(numerator), isDifferential(denominator), denominator.count > 1, upper.isPlain, lower.isPlain {
            return Atom(text: "\(upper.text) \(lower.text)", kind: .prefix)
        }
        if chinese {
            if upper.isPlain, lower.isPlain, !lower.isSigned {
                return Atom(text: "\(lower.text) 分之 \(upper.text)", kind: .fraction)
            }
            guard !(upper.atoms + lower.atoms).contains(where: { $0.kind == .longFraction }), upper.depth < 2 else {
                throw Unsupported()
            }
            return .open("分子 \(upper.text)，分母 \(lower.text)", inside: lower, kind: .longFraction)
        }
        guard upper.isPlain || upper.depth == 0 else { throw Unsupported() }
        let top = upper.isPlain ? upper.text : "the quantity \(upper.text),"
        if lower.isPlain, lower.atoms.count == 1 {
            return Atom(text: "\(top) over \(lower.text)", kind: .fraction)
        }
        return .open("\(top) over the quantity \(lower.text)", inside: lower, kind: .fraction)
    }

    private mutating func bounds() throws -> (lower: [MathToken]?, upper: [MathToken]?) {
        var lower: [MathToken]?
        var upper: [MathToken]?
        while current == .subscript || current == .superscript {
            let isLower = current == .subscript
            position += 1
            let value = try argument()
            if isLower { lower = value } else { upper = value }
        }
        return (lower, upper)
    }

    private func bound(_ tokens: [MathToken]) throws -> String {
        let result = try phrase(tokens)
        guard result.depth == 0 else { throw Unsupported() }
        return result.text
    }

    private mutating func bigOperator(zh: String, en: String) throws -> Atom {
        let (lower, upper) = try bounds()
        guard let lower else {
            guard upper == nil else { throw Unsupported() }
            return Atom(text: say(zh, "the \(en) of"), kind: .prefix)
        }
        guard let upper else {
            let range = try bound(lower)
            return Atom(text: say("对 \(range) \(zh)", "the \(en) over \(range) of"), kind: .prefix)
        }
        let parts = lower.split(separator: .char("="), maxSplits: 1).map(Array.init)
        guard parts.count == 2 else { throw Unsupported() }
        let index = try bound(parts[0])
        let from = try bound(parts[1])
        let to = try bound(upper)
        return Atom(text: say("\(index) 从 \(from) 到 \(to) \(zh)", "the \(en) from \(index) equals \(from) to \(to) of"), kind: .prefix)
    }

    // MARK: 上下标

    private mutating func scripts(on base: Atom) throws -> Atom {
        var sub: [MathToken]?
        var sup: [MathToken]?
        var primes = 0
        while let token = current {
            if token == .char("'") {
                primes += 1
                position += 1
            } else if token == .subscript, sub == nil {
                position += 1
                sub = try argument()
            } else if token == .superscript, sup == nil {
                position += 1
                let value = try argument()
                if !value.isEmpty, value.allSatisfy({ $0 == .char("'") }) {
                    primes += value.count
                } else {
                    sup = value
                }
            } else {
                break
            }
        }
        if sub == nil, sup == nil, primes == 0 { return base }

        var result = base
        if base.kind == .function {
            guard primes == 0, sub == nil || (base.text == "log" && sup == nil) else { throw Unsupported() }
            if let sub {
                let value = try single(sub)
                result.text += say(" 以 \(value) 为底", " base \(value) of")
            } else if let sup {
                switch sup {
                case [.char("2")]: result.text += say(" 平方", " squared")
                case [.char("3")]: result.text += say(" 立方", " cubed")
                default: throw Unsupported()
                }
            }
            return result
        }
        if sub != nil || primes > 0 {
            guard base.isSingle, primes <= 2 else { throw Unsupported() }
        }
        if let sub {
            let value = try phrase(sub)
            if value.isSingle || (value.isPlain && !value.isSigned && value.atoms.allSatisfy(\.isSingle)) {
                result.text += " " + value.text
            } else {
                // 复杂的下标没有明确结尾，再接撇号或乘方就说不清了。
                guard sup == nil, primes == 0 else { throw Unsupported() }
                return .open("\(base.text) \(say("下标", "sub")) \(value.text)", inside: value, kind: base.kind)
            }
        }
        if primes > 0 { result.text += primes == 1 ? say(" 撇", " prime") : say(" 两撇", " double prime") }
        guard let sup else { return result }

        // 没有明确结尾、或前缀读法的内容，先整体括起来再乘方。
        if result.isOpen || result.kind == .prefix || result.kind == .fraction || result.kind == .longFraction {
            result = wrapped(result.text)
        }
        return try power(sup, on: result)
    }

    private func power(_ sup: [MathToken], on base: Atom) throws -> Atom {
        func suffixed(_ zh: String, _ en: String) -> Atom {
            let needsSpace = !chinese || base.text.last.map { $0.isASCII } ?? false
            return Atom(text: base.text + (needsSpace ? " " : "") + say(zh, en))
        }
        if base.kind == .blackboard {
            let dimension = try phrase(sup)
            let text = "\(base.text) \(dimension.text)"
            return dimension.isSingle ? Atom(text: text) : .open(text, inside: dimension)
        }
        let isDigit = base.text.first?.isNumber ?? false
        let isUppercase = base.text.count == 1 && base.text.first!.isUppercase
        switch sup {
        case [.char("2")]: return suffixed("的平方", "squared")
        case [.char("3")]: return suffixed("的立方", "cubed")
        case [.char("*")], [.command("ast")]: return suffixed("星", "star")
        case [.command("circ")], [.command("degree")]: return suffixed("度", "degrees")
        case [.command("top")], [.command("intercal")], [.text("T")],
             [.char("T")] where !isDigit && base.text != "e":
            return suffixed("的转置", "transpose")
        case [.char("-"), .char("1")] where isUppercase || "fgh".contains(base.text):
            var inverse = suffixed("的逆", "inverse")
            inverse.kind = base.kind
            return inverse
        case [.char("+")], [.char("-")]:
            throw Unsupported()
        default:
            break
        }
        // x^{(i)} 是编号，不是乘方。
        if sup.count >= 3, sup.first == .char("("), sup.last == .char(")") {
            let index = try single(Array(sup.dropFirst().dropLast()))
            return Atom(text: say("\(base.text) 上标 \(index)", "\(base.text) superscript \(index)"))
        }
        let exponent = try phrase(sup)
        if chinese { return suffixed("的 \(exponent.text) 次方", "") }
        if exponent.isSingle || exponent.isSignedSingle { return suffixed("", "to the \(exponent.text)") }
        return .open("\(base.text) to the quantity \(exponent.text)", inside: exponent)
    }
}
