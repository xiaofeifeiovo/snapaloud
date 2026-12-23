import Foundation

/// 首次启动时，从两个旧项目的配置里带入 key 和模型。只读，不改动旧文件。
enum LegacyImport {
    static let screenshotOCR = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/ScreenshotOCR/config.json")
    static let ttsTool = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/tts-tool/config.json")

    static func importedConfig() -> AppConfig {
        config(ocr: try? Data(contentsOf: screenshotOCR), tts: try? Data(contentsOf: ttsTool))
    }

    static func config(ocr: Data?, tts: Data?) -> AppConfig {
        var config = AppConfig()
        if let root = object(ocr) {
            let keys = root["api_keys"] as? [String: String] ?? [:]
            let model = (root["model"] as? String ?? "").trimmed
            let openRouterKey = keys["OPENROUTER_API_KEY"] ?? ""
            config.openAI.apiKey = openRouterKey
            if model.hasPrefix("qwen"), !model.contains("/") {
                config.ocr.baseURL = "https://dashscope.aliyuncs.com/compatible-mode/v1"
                config.ocr.apiKey = keys["DASHSCOPE_API_KEY"] ?? ""
            } else if model.hasPrefix("mimo"), !model.contains("/") {
                config.ocr.baseURL = "https://token-plan-cn.xiaomimimo.com/v1"
                config.ocr.apiKey = keys["MIMO_API_KEY"] ?? ""
            } else {
                config.ocr.apiKey = openRouterKey
            }
            if !model.isEmpty { config.ocr.model = model }
            switch root["format"] as? String {
            case "markdown": config.ocr.format = .markdown
            case "plain": config.ocr.format = .plain
            case "formula": config.ocr.format = .formula
            default: config.ocr.format = .latex
            }
        }
        if let providers = object(tts)?["providers"] as? [String: Any],
           let qwen = providers["qwen"] as? [String: Any] {
            config.qwen.apiKey = qwen["api_key"] as? String ?? ""
            if let model = qwen["model"] as? String, !model.isEmpty { config.qwen.model = model }
        }
        if config.qwen.apiKey.isEmpty, !config.openAI.apiKey.isEmpty { config.speechService = .openAI }
        return config
    }

    private static func object(_ data: Data?) -> [String: Any]? {
        data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }
}
