import Foundation

/// 校对预览用的样式标记。Markdown 的 ** 紧挨着中文标点时会失效，也表达不了颜色和上下标，
/// 所以用私有字符标出范围，由 reader.js 换成标签。
struct TextStyle: Equatable {
    static let open: Character = "\u{E007}"
    static let middle: Character = "\u{E008}"
    static let close: Character = "\u{E009}"

    /// HTML 标签名，可以带一个类名，例如 span.box。
    let tag: String
    var css = ""

    var opening: String { "\(Self.open)\(tag)\(css.isEmpty ? "" : " \(css)")\(Self.middle)" }

    func wrap(_ content: String) -> String { content.isEmpty ? "" : "\(opening)\(content)\(Self.close)" }

    static let code = TextStyle(tag: "code")
    /// 预览不了的命令，原样显示。
    static let unsupported = TextStyle(tag: "code.raw")

    /// 色块里的字固定用深色，否则深色模式下是浅底浅字。
    static func box(_ color: String?) -> TextStyle {
        TextStyle(tag: "mark", css: color.map { "background:\($0);color:#17223b" } ?? "")
    }

    static func text(_ color: String?) -> TextStyle {
        // 深色模式下黑字看不见，蓝字看不清：黑色就用默认字色，其他颜色按 reader.css 里的 --lift 提亮。
        let visible = color == "black" ? nil : color
        return TextStyle(tag: "font", css: visible.map { "color:color-mix(in srgb, \($0), var(--ink) var(--lift))" } ?? "")
    }
}

enum LatexStyles {
    /// 花括号里的文字带样式。
    static let commands: [String: TextStyle] = {
        let b = TextStyle(tag: "b"), i = TextStyle(tag: "i"), u = TextStyle(tag: "u"), s = TextStyle(tag: "s")
        let box = TextStyle(tag: "span.box")
        return ["textbf": b, "textit": i, "textsl": i, "emph": i, "texttt": .code,
                "underline": u, "uline": u, "uwave": u, "sout": s, "st": s, "hl": .box("yellow"),
                "textsuperscript": TextStyle(tag: "sup"), "textsubscript": TextStyle(tag: "sub"),
                "fbox": box, "framebox": box,
                "textnormal": normal, "textmd": medium, "textup": upright]
    }()

    /// 从出现的地方一直影响到所在的花括号或环境结束。
    static let declarations: [String: TextStyle] = {
        let b = TextStyle(tag: "b"), i = TextStyle(tag: "i")
        return ["bf": b, "bfseries": b, "it": i, "itshape": i, "sl": i, "slshape": i, "em": i,
                "tt": .code, "ttfamily": .code,
                "normalfont": normal, "rm": normal, "mdseries": medium, "upshape": upright]
    }()

    private static let normal = TextStyle(tag: "span.normal")
    private static let medium = TextStyle(tag: "span.medium")
    private static let upright = TextStyle(tag: "span.upright")

    static let symbols: [String: String] = [
        "textbullet": "•", "textendash": "–", "textemdash": "—", "textless": "\\<", "textgreater": "\\>", "textbar": "\\|",
        "textunderscore": "\\_", "textasteriskcentered": "\\*", "textasciicircum": "\\^", "textquotesingle": "'",
        "textquoteleft": "‘", "textquoteright": "’", "textquotedblleft": "“", "textquotedblright": "”",
        "textdegree": "°", "degree": "°", "copyright": "©", "textcopyright": "©", "textregistered": "®", "texttrademark": "™",
        "checkmark": "✓", "S": "§", "P": "¶", "dag": "†", "ddag": "‡", "pounds": "£", "euro": "€", "texteuro": "€",
        "ss": "ß", "ae": "æ", "AE": "Æ", "oe": "œ", "OE": "Œ", "aa": "å", "AA": "Å", "o": "ø", "O": "Ø", "l": "ł", "L": "Ł", "i": "ı",
    ]

    /// 重音命令对应的组合字符。
    static let accents: [String: Character] = [
        "'": "\u{301}", "`": "\u{300}", "^": "\u{302}", "\"": "\u{308}", "~": "\u{303}", "=": "\u{304}", ".": "\u{307}",
        "c": "\u{327}", "v": "\u{30C}", "u": "\u{306}", "H": "\u{30B}", "r": "\u{30A}", "k": "\u{328}", "d": "\u{323}", "b": "\u{331}",
    ]

    private static let colors: Set<String> = [
        "red", "green", "blue", "cyan", "magenta", "yellow", "black", "white", "gray", "darkgray", "lightgray",
        "brown", "lime", "olive", "orange", "pink", "purple", "teal", "violet",
    ]

    /// xcolor 的颜色转成 CSS：red、gray!20、blue!10!white、[HTML]{F5F5F5}、[rgb]{0.9,0.9,1}。认不出时返回 nil。
    static func color(_ value: String, model: String? = nil) -> String? {
        let value = value.trimmed
        func rgb(count: Int, scale: Double) -> String? {
            let numbers = value.split(separator: ",").compactMap { Double(String($0).trimmed) }
            guard numbers.count == count, numbers.allSatisfy({ (0...255 / scale).contains($0) }) else { return nil }
            let levels = numbers.map { String(Int(($0 * scale).rounded())) }
            return "rgb(\((count == 1 ? [levels[0], levels[0], levels[0]] : levels).joined(separator: ", ")))"
        }
        switch model?.trimmed {
        case "HTML": return value.matches(pattern: "^[0-9A-Fa-f]{6}$") ? "#\(value)" : nil
        case "RGB": return rgb(count: 3, scale: 1)
        case "rgb": return rgb(count: 3, scale: 255)
        case "gray": return rgb(count: 1, scale: 255)
        case .some: return nil
        case nil: break
        }
        let parts = value.components(separatedBy: "!")
        guard colors.contains(parts[0]) else { return nil }
        if parts.count == 1 { return parts[0] }
        let other = parts.count == 3 ? parts[2] : "white"
        guard parts.count <= 3, let percent = Double(parts[1]), (0...100).contains(percent), colors.contains(other) else { return nil }
        return "color-mix(in srgb, \(parts[0]) \(parts[1])%, \(other))"
    }
}
