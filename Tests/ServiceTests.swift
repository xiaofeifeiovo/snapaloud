import Foundation

private func json(_ text: String) -> Data { Data(text.utf8) }

private func message(_ work: () throws -> Void) -> String {
    do { try work() } catch { return error.localizedDescription }
    return ""
}

/// 闲置后要换新会话，连续请求要复用。
private func testSessionPool() {
    let pool = SessionPool(idleLimit: 10)
    let start = Date()
    let first = pool.begin(now: start)
    pool.finish(first, succeeded: true, now: start + 2)
    let second = pool.begin(now: start + 11)
    expectTrue(second === first, "结束后 10 秒内复用会话")
    pool.finish(second, succeeded: true, now: start + 12)
    let third = pool.begin(now: start + 23)
    expectTrue(third !== first, "闲置超过 10 秒换新会话")
    let parallel = pool.begin(now: start + 24)
    expectTrue(parallel === third, "并行请求共用会话")
    pool.finish(third, succeeded: false, now: start + 25)
    let fourth = pool.begin(now: start + 25)
    expectTrue(fourth !== third, "失败或取消后换新会话")
    pool.finish(parallel, succeeded: true, now: start + 26)
    let fifth = pool.begin(now: start + 27)
    expectTrue(fifth === fourth, "旧会话结束不影响新会话")
    pool.finish(fourth, succeeded: true, now: start + 28)
    pool.finish(fifth, succeeded: true, now: start + 28)
    let retry = pool.begin(isFresh: true, now: start + 29)
    expectTrue(retry !== fourth, "重发时换新会话")
    pool.finish(retry, succeeded: true, now: start + 30)
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var counts: [String: Int] = [:]
    func add(_ name: String) { lock.withLock { counts[name, default: 0] += 1 } }
    subscript(_ name: String) -> Int { lock.withLock { counts[name] ?? 0 } }
}

private func wait<T: Sendable>(_ work: @escaping @Sendable () async -> T) -> T {
    let done = DispatchSemaphore(value: 0)
    nonisolated(unsafe) var result: T?
    Task.detached {
        result = await work()
        done.signal()
    }
    done.wait()
    return result!
}

/// 请求迟迟没有响应时要重发，正常时只发一份。
private func testHedging() {
    let counter = Counter()
    let hang: @Sendable (String) async throws -> Void = { name in
        do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch {
            counter.add("\(name)取消")
            throw error
        }
    }
    let start = Date()
    let value = wait {
        try? await HTTPClient.hedged(after: 0.1) { attempt, _ -> Int in
            counter.add("卡住")
            if attempt == 0 { try await hang("卡住") }
            return attempt
        }
    }
    expect(value, 1, "第一份卡住时用第二份")
    expect([counter["卡住"], counter["卡住取消"]], [2, 1], "用上第二份后取消第一份")
    expectTrue(Date().timeIntervalSince(start) < 2, "不等第一份")

    expect(wait { try? await HTTPClient.hedged(after: 0.1) { attempt, _ -> Int in counter.add("正常"); return attempt } }, 0, "正常时用第一份")
    expect(counter["正常"], 1, "正常时只发一份")

    let failed = wait { () -> String in
        do {
            _ = try await HTTPClient.hedged(after: 0.1) { _, _ -> Int in counter.add("报错"); throw ServiceError(message: "key 无效") }
            return ""
        } catch { return error.localizedDescription }
    }
    expect(failed, "key 无效", "马上报错时直接返回原因")
    expect(counter["报错"], 1, "马上报错时不重发")

    let late = wait {
        try? await HTTPClient.hedged(after: 0.1) { attempt, _ -> Int in
            if attempt == 1 { throw ServiceError(message: "限流") }
            try await Task.sleep(nanoseconds: 300_000_000)
            return attempt
        }
    }
    expect(late, 0, "第二份报错时继续等第一份")

    let timeouts = Counter()
    _ = wait {
        try? await HTTPClient.hedged(after: 0.1, limit: 1) { attempt, timeout -> Int in
            timeouts.add("\(attempt):\(Int((timeout * 10).rounded()))")
            try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            throw ServiceError(message: "超时")
        }
    }
    expect([timeouts["0:10"], timeouts["1:9"], timeouts["2:8"]], [1, 1, 1], "重发后总时限不变")

    wait {
        let task = Task { try await HTTPClient.hedged(after: 0.1) { _, _ -> Int in counter.add("关闭"); try await hang("关闭"); return 0 } }
        try? await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()
        _ = try? await task.value
        try? await Task.sleep(nanoseconds: 200_000_000)
    }
    expect([counter["关闭"], counter["关闭取消"]], [1, 1], "停止朗读后不再重发")

    expect(QwenSynthesizer.patience(for: String(repeating: "字", count: 20)), 6, "短句等 6 秒")
    expect(QwenSynthesizer.patience(for: String(repeating: "字", count: 180)), 14, "长句多等一会儿")
}

func runServiceTests() {
    testSessionPool()
    testHedging()
    // 地址
    let url = { (base: String) in try? HTTPClient.endpoint(base, path: "/chat/completions").absoluteString }
    expect(url("https://a.com/v1"), "https://a.com/v1/chat/completions", "普通地址")
    expect(url(" https://a.com/v1// "), "https://a.com/v1/chat/completions", "多余的斜杠和空格")
    expect(url("https://a.com/v1/chat/completions"), "https://a.com/v1/chat/completions", "填了完整地址")
    expect(url("http://localhost:8000/v1"), "http://localhost:8000/v1/chat/completions", "本机服务")
    expect(url("http://a.com/v1"), nil, "远程服务不允许明文传 key")
    expect(url("a.com"), nil, "缺少协议")
    expect(url(""), nil, "空地址")
    expectTrue(message { _ = try HTTPClient.postJSON(URL(string: "https://a.com")!, apiKey: " ", body: [:], timeout: 1) }.contains("API Key"), "没有 key")

    // 千问
    let audio = try? QwenSynthesizer.audioURL(in: json(#"{"output":{"audio":{"url":"http://b.aliyuncs.com/x.wav?Expires=1&Signature=a%2Bb%3D"}}}"#))
    expect(audio?.absoluteString, "https://b.aliyuncs.com/x.wav?Expires=1&Signature=a%2Bb%3D", "改成 https 且不破坏签名")
    expectTrue(message { _ = try QwenSynthesizer.audioURL(in: json(#"{"message":"出错了"}"#)) }.contains("出错了"), "千问没有返回音频")
    func type(_ text: String, _ language: SpeechLanguage) -> String? {
        (QwenSynthesizer.body(text: text, language: language, config: QwenConfig())["input"] as? [String: Any])?["language_type"] as? String
    }
    expect(type("你好", .chinese), "Chinese", "中文语种")
    expect(type("Hello", .english), "English", "英文语种")
    expect(type("こんにちは", .chinese), "Auto", "日文语种")

    // OpenRouter 音色
    expect(OpenAISynthesizer.parseVoices(json(#"{"data":{"output_modalities":[{"type":"speech","supported_parameters":{"voice":{"values":["a","b"]}}}]}}"#)), ["a", "b"], "音色列表")
    expect(OpenAISynthesizer.parseVoices(json(#"{"id":"x"}"#)), [], "没有音色列表")

    // OCR
    expect(try? OCRClient.text(in: json(#"{"choices":[{"message":{"content":"文字"}}]}"#)), "文字", "OCR 文本")
    expect(try? OCRClient.text(in: json(#"{"choices":[{"message":{"content":[{"type":"text","text":"甲"},{"type":"text","text":"乙"}]}}]}"#)), "甲乙", "OCR 分段返回")
    expectTrue(message { _ = try OCRClient.text(in: json(#"{"choices":[{"finish_reason":"length","message":{"content":"半截"}}]}"#)) }.contains("截断"), "OCR 被截断")
    expectTrue(message { _ = try OCRClient.text(in: json("not json")) }.contains("无法解析"), "OCR 返回异常")

    // 错误信息
    expect(HTTPClient.describe(status: 401, body: json(#"{"error":{"message":"bad key"}}"#)), "API Key 无效或没有权限（401）：bad key", "key 错误")
    expect(HTTPClient.describe(status: 500, body: Data()), "接口返回 500", "空响应")

    // 配置
    let partial = try? AppConfig.decode(json(#"{"qwen":{"voice":"Cherry"}}"#))
    expect(partial?.qwen.voice, "Cherry", "读取旧配置的已有字段")
    expect(partial?.qwen.model, "qwen3-tts-flash", "旧配置缺少的字段用默认值")
    expect(partial?.hotKeys, HotKeyAction.defaults, "旧配置缺少快捷键")
    expect(partial?.showsWindow, HotKeyAction.windowDefaults, "旧配置缺少弹窗开关")
    let toggled = try? AppConfig.decode(json(#"{"showsWindow":{"speakClipboard":false}}"#))
    expect(HotKeyAction.allCases.map { toggled?.opensWindow(for: $0) }, [false, true, false], "只存了一个弹窗开关")
    expect((try? JSONEncoder().encode(AppConfig())).flatMap { try? AppConfig.decode($0) }, AppConfig(), "保存后读回")

    // 导入
    let imported = LegacyImport.config(
        ocr: json(#"{"model":"google/x","format":"tex","api_keys":{"OPENROUTER_API_KEY":"or"}}"#),
        tts: json(#"{"providers":{"qwen":{"model":"qwen3-tts-flash","api_key":"qw"}}}"#))
    expect(imported.ocr.apiKey, "or", "导入 OCR key")
    expect(imported.ocr.model, "google/x", "导入 OCR 模型")
    expect(imported.openAI.apiKey, "or", "OpenRouter key 同时用于 TTS")
    expect(imported.qwen.apiKey, "qw", "导入千问 key")
    expect(imported.speechService, .qwen, "有千问 key 时默认千问")
    expect(LegacyImport.config(ocr: nil, tts: nil), AppConfig(), "没有旧配置")
    let onlyRouter = LegacyImport.config(ocr: json(#"{"api_keys":{"OPENROUTER_API_KEY":"or"}}"#), tts: nil)
    expect(onlyRouter.speechService, .openAI, "没有千问 key 时改用 OpenRouter")
}
