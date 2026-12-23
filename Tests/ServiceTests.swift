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
}

func runServiceTests() {
    testSessionPool()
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
