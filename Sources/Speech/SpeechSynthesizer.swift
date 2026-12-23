import Foundation

protocol SpeechSynthesizer: Sendable {
    /// 返回一段完整的音频文件数据（WAV 或 MP3）。
    func synthesize(_ text: String, language: SpeechLanguage) async throws -> Data
}

extension AppConfig {
    func makeSynthesizer() -> SpeechSynthesizer {
        speechService == .qwen ? QwenSynthesizer(config: qwen) : OpenAISynthesizer(config: openAI)
    }
}

/// 阿里云百炼的私有接口。先返回音频地址，再下载。
struct QwenSynthesizer: SpeechSynthesizer {
    static let endpoint = URL(string: "https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation")!

    let config: QwenConfig

    func synthesize(_ text: String, language: SpeechLanguage) async throws -> Data {
        try await HTTPClient.hedged(after: Self.patience(for: text)) { attempt, timeout in
            let request = try HTTPClient.postJSON(Self.endpoint, apiKey: config.apiKey,
                                                  body: Self.body(text: text, language: language, config: config), timeout: timeout)
            let (data, _) = try await HTTPClient.send(request, onFreshConnection: attempt > 0)
            let url = try Self.audioURL(in: data)
            return try await HTTPClient.send(URLRequest(url: url, timeoutInterval: timeout)).0
        }
    }

    /// 等多久算不正常。实测十几个字约 1 秒，180 字约 7.6 秒，这里按两倍以上留余量。
    static func patience(for text: String) -> TimeInterval {
        5 + Double(SpeechPlanner.weight(text)) / 40
    }

    static func body(text: String, language: SpeechLanguage, config: QwenConfig) -> [String: Any] {
        let type = SpeechLanguage.needsAutoDetection(text) ? "Auto" : language == .chinese ? "Chinese" : "English"
        return [
            "model": config.model.trimmed,
            "input": ["text": text, "voice": config.voice.trimmed, "language_type": type],
        ]
    }

    static func audioURL(in data: Data) throws -> URL {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let audio = (root?["output"] as? [String: Any])?["audio"] as? [String: Any]
        guard let address = audio?["url"] as? String, var parts = URLComponents(string: address) else {
            throw ServiceError(message: "千问没有返回音频：\(HTTPClient.errorDetail(in: data))")
        }
        // 返回的是 http 地址，会被系统拦截；同一地址支持 https。
        parts.scheme = "https"
        guard let url = parts.url, url.host != nil else { throw ServiceError(message: "千问返回的音频地址无效") }
        return url
    }
}

/// OpenAI 兼容的 /audio/speech，包括 OpenRouter。
struct OpenAISynthesizer: SpeechSynthesizer {
    let config: OpenAISpeechConfig

    func synthesize(_ text: String, language: SpeechLanguage) async throws -> Data {
        let url = try HTTPClient.endpoint(config.baseURL, path: "/audio/speech")
        // pcm 不带采样率信息，wav 又不是所有模型都支持，所以统一要 mp3。
        let body: [String: Any] = [
            "model": config.model.trimmed, "input": text, "voice": config.voice.trimmed, "response_format": "mp3",
        ]
        let request = try HTTPClient.postJSON(url, apiKey: config.apiKey, body: body, timeout: 60)
        let (data, response) = try await HTTPClient.send(request)
        let type = response.value(forHTTPHeaderField: "Content-Type") ?? ""
        guard !data.isEmpty, !type.contains("json"), !type.contains("text/") else {
            throw ServiceError(message: "接口没有返回音频：\(HTTPClient.errorDetail(in: data))")
        }
        return data
    }

    /// OpenRouter 公开了每个模型的音色列表，不需要 key。
    static func voices(baseURL: String, model: String) async throws -> [String] {
        let url = try HTTPClient.endpoint(baseURL, path: "/audio/speech/models/\(model.trimmed)")
        let (data, _) = try await HTTPClient.send(URLRequest(url: url, timeoutInterval: 20))
        return parseVoices(data)
    }

    static func parseVoices(_ data: Data) -> [String] {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let model = root?["data"] as? [String: Any] ?? root
        let outputs = model?["output_modalities"] as? [[String: Any]] ?? []
        for output in outputs {
            let parameters = output["supported_parameters"] as? [String: Any]
            if let values = (parameters?["voice"] as? [String: Any])?["values"] as? [String] { return values }
        }
        return []
    }
}
