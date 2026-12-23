import Foundation

enum SpeechLanguage: String {
    case chinese
    case english

    /// 按汉字和拉丁字母的比例判断。没有任何文字时返回 nil，由调用方决定默认值。
    static func detect(_ text: String) -> SpeechLanguage? {
        var cjk = 0
        var latin = 0
        for scalar in text.unicodeScalars {
            if scalar.isCJK {
                cjk += 1
            } else if scalar.isASCIILetter {
                latin += 1
            }
        }
        if cjk == 0 && latin == 0 { return nil }
        // 一个英文单词约 5 个字母，所以夹杂英文术语的中文仍算中文。
        return cjk * 5 >= latin && cjk > 0 ? .chinese : .english
    }

    /// 日文假名或韩文，交给语音服务自己判断语种。
    static func needsAutoDetection(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x3040...0x30FF).contains(scalar.value) || (0xAC00...0xD7AF).contains(scalar.value)
        }
    }
}

extension Unicode.Scalar {
    var isCJK: Bool {
        (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value)
            || (0x20000...0x2FA1F).contains(value)
    }

    var isASCIILetter: Bool {
        (0x41...0x5A).contains(value) || (0x61...0x7A).contains(value)
    }
}

extension Character {
    var isCJK: Bool { unicodeScalars.contains { $0.isCJK } }
    var isASCIILetter: Bool { unicodeScalars.count == 1 && unicodeScalars.first!.isASCIILetter }
    var isASCIIDigit: Bool { self >= "0" && self <= "9" }
}

extension String {
    var containsCJK: Bool { unicodeScalars.contains { $0.isCJK } }

    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    func replacing(pattern: String, with template: String,
                   options: NSRegularExpression.Options = []) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return self }
        return regex.stringByReplacingMatches(in: self, range: NSRange(startIndex..., in: self),
                                              withTemplate: template)
    }

    func matches(pattern: String, options: NSRegularExpression.Options = []) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return false }
        return regex.firstMatch(in: self, range: NSRange(startIndex..., in: self)) != nil
    }

    /// 逐个替换匹配项；groups[0] 是整段匹配，未参与匹配的分组为空字符串。
    func replacingMatches(of pattern: String, options: NSRegularExpression.Options = [],
                          using transform: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return self }
        var result = ""
        var cursor = startIndex
        for match in regex.matches(in: self, range: NSRange(startIndex..., in: self)) {
            guard let range = Range(match.range, in: self) else { continue }
            let groups = (0..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: self).map { String(self[$0]) } ?? ""
            }
            result += self[cursor..<range.lowerBound]
            result += transform(groups)
            cursor = range.upperBound
        }
        return result + self[cursor...]
    }
}
