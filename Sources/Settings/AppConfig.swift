import Foundation

enum OCRFormat: String, Codable, CaseIterable, Identifiable {
    case latex, markdown, plain, formula

    var id: String { rawValue }

    var title: String {
        switch self {
        case .latex: return "LaTeX"
        case .markdown: return "Markdown"
        case .plain: return "纯文本"
        case .formula: return "公式"
        }
    }
}

enum SpeechService: String, Codable, CaseIterable, Identifiable {
    case qwen, openAI

    var id: String { rawValue }
    var title: String { self == .qwen ? "千问直连" : "OpenAI 兼容" }
}

struct OCRConfig: Codable, Equatable {
    var baseURL = "https://openrouter.ai/api/v1"
    var apiKey = ""
    var model = "google/gemini-3.5-flash-lite"
    var format = OCRFormat.latex
}

struct QwenConfig: Codable, Equatable {
    var apiKey = ""
    var model = "qwen3-tts-flash"
    var voice = "Aiden"
}

struct OpenAISpeechConfig: Codable, Equatable {
    var baseURL = "https://openrouter.ai/api/v1"
    var apiKey = ""
    var model = "qwen/qwen-audio-3.1-tts-flash"
    var voice = "longanhuan_v3.1"
}

struct HotKey: Codable, Equatable {
    /// 虚拟键码和 Carbon 修饰键。
    var keyCode: UInt32
    var modifiers: UInt32
}

struct AppConfig: Codable, Equatable {
    var ocr = OCRConfig()
    var speechService = SpeechService.qwen
    var qwen = QwenConfig()
    var openAI = OpenAISpeechConfig()
    var hotKeys = HotKeyAction.defaults
    var chineseFormulaLimit = 15
    var englishFormulaLimit = 10

    var formulaLimits: MathSpeaker.Limits {
        .init(chineseCharacters: chineseFormulaLimit, englishWords: englishFormulaLimit)
    }

    /// 以默认值为底，再覆盖已保存的字段。以后新增设置项时，旧配置仍能读取。
    static func decode(_ data: Data) throws -> AppConfig {
        let defaults = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppConfig())) as? [String: Any] ?? [:]
        guard let saved = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        func merge(_ base: [String: Any], _ overlay: [String: Any]) -> [String: Any] {
            base.merging(overlay) { old, new in
                if let old = old as? [String: Any], let new = new as? [String: Any] { return merge(old, new) }
                return new
            }
        }
        return try JSONDecoder().decode(AppConfig.self, from: JSONSerialization.data(withJSONObject: merge(defaults, saved)))
    }

    var isSpeechReady: Bool {
        !(speechService == .qwen ? qwen.apiKey : openAI.apiKey).trimmed.isEmpty
    }
}

enum HotKeyAction: String, Codable, CaseIterable {
    case captureToClipboard, captureToSpeech, speakClipboard

    var title: String {
        switch self {
        case .captureToClipboard: return "截图复制"
        case .captureToSpeech: return "截图朗读"
        case .speakClipboard: return "朗读剪贴板"
        }
    }

    var summary: String {
        switch self {
        case .captureToClipboard: return "框选屏幕，识别后复制"
        case .captureToSpeech: return "框选屏幕，识别后打开窗口朗读"
        case .speakClipboard: return "直接朗读已复制的文字"
        }
    }

    // Carbon 的 cmdKey、shiftKey、optionKey。
    static let command: UInt32 = 1 << 8
    static let shift: UInt32 = 1 << 9
    static let option: UInt32 = 1 << 11
    static let control: UInt32 = 1 << 12

    static let defaults: [String: HotKey] = [
        captureToClipboard.rawValue: HotKey(keyCode: 22, modifiers: command | shift), // ⌘⇧6
        captureToSpeech.rawValue: HotKey(keyCode: 22, modifiers: command | option), // ⌘⌥6
        speakClipboard.rawValue: HotKey(keyCode: 17, modifiers: command | option), // ⌘⌥T
    ]
}
