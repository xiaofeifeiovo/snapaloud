import Foundation

struct OCRClient {
    let config: OCRConfig

    func recognize(png: Data, format: OCRFormat) async throws -> String {
        let url = try HTTPClient.endpoint(config.baseURL, path: "/chat/completions")
        let request = try HTTPClient.postJSON(url, apiKey: config.apiKey,
                                              body: Self.body(png: png, format: format, model: config.model), timeout: 60)
        let (data, _) = try await HTTPClient.send(request)
        let text = ReadingDocument.withoutOuterFence(try Self.text(in: data))
        guard !text.isEmpty else { throw ServiceError(message: "没有识别到文字") }
        return text
    }

    static func body(png: Data, format: OCRFormat, model: String) -> [String: Any] {
        [
            "model": model.trimmed,
            "temperature": 0.1,
            "messages": [
                ["role": "system", "content": OCRPrompts.system(for: format)],
                ["role": "user", "content": [
                    ["type": "image_url", "image_url": ["url": "data:image/png;base64," + png.base64EncodedString()]],
                    ["type": "text", "text": "请处理这张图片。"],
                ] as [[String: Any]]],
            ] as [[String: Any]],
        ]
    }

    static func text(in data: Data) throws -> String {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let choice = (root?["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any] else {
            throw ServiceError(message: "OCR 接口返回的内容无法解析：\(HTTPClient.errorDetail(in: data))")
        }
        if choice["finish_reason"] as? String == "length" {
            throw ServiceError(message: "截图里的文字太多，结果被截断了，请分几次截")
        }
        if let text = message["content"] as? String { return text }
        // 有的服务把内容拆成多段返回。
        let parts = message["content"] as? [[String: Any]] ?? []
        return parts.compactMap { $0["text"] as? String }.joined()
    }
}
