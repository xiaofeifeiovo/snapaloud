import AppKit
import ServiceManagement

enum SettingsPage: CaseIterable {
    case ocr, speech, features, general

    var title: String {
        switch self {
        case .ocr: return "OCR 识别"
        case .speech: return "TTS 朗读"
        case .features: return "功能"
        case .general: return "通用"
        }
    }

    var symbol: String {
        switch self {
        case .ocr: return "text.viewfinder"
        case .speech: return "speaker.wave.2"
        case .features: return "command"
        case .general: return "gearshape"
        }
    }
}

@MainActor
final class SettingsModel: ObservableObject {
    enum TestResult: Equatable {
        case none, running, success(String), failure(String)
    }

    @Published var page = SettingsPage.ocr
    @Published var ocrTest = TestResult.none
    @Published var speechTest = TestResult.none
    @Published var voices: [String] = []
    @Published var voicesMessage: String?
    @Published var hotKeyMessage: String?
    @Published var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginMessage: String?

    let player = SpeechPlayer()
    var onRecordingHotKey: ((Bool) -> Void)?
    private let store: ConfigStore

    init(store: ConfigStore) {
        self.store = store
    }

    func testOCR() {
        ocrTest = .running
        let config = store.config.ocr
        Task {
            do {
                let text = try await OCRClient(config: config).recognize(png: Self.sampleImage(), format: .plain)
                ocrTest = .success("识别成功：\(text)")
            } catch {
                ocrTest = .failure(error.localizedDescription)
            }
        }
    }

    func testSpeech() {
        speechTest = .running
        let synthesizer = store.config.makeSynthesizer()
        Task {
            do {
                let data = try await synthesizer.synthesize("你好，这是一段试听。", language: .chinese)
                player.play([.speech(text: "", language: .chinese)], using: ReadyClip(data: data))
                speechTest = .success("合成成功")
            } catch {
                speechTest = .failure(error.localizedDescription)
            }
        }
    }

    func loadVoices() {
        let config = store.config.openAI
        voicesMessage = "正在读取…"
        Task {
            do {
                voices = try await OpenAISynthesizer.voices(baseURL: config.baseURL, model: config.model)
                voicesMessage = voices.isEmpty ? "这个服务没有提供音色列表，请手动填写" : "共 \(voices.count) 个音色"
            } catch {
                voices = []
                voicesMessage = "没有读到音色列表，请手动填写"
            }
        }
    }

    func setHotKey(_ hotKey: HotKey, for action: HotKeyAction) {
        if let other = HotKeyAction.allCases.first(where: { $0 != action && store.config.hotKeys[$0.rawValue] == hotKey }) {
            hotKeyMessage = "\(hotKey.title) 已经用于“\(other.title)”"
            return
        }
        hotKeyMessage = nil
        store.config.hotKeys[action.rawValue] = hotKey
    }

    func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginMessage = SMAppService.mainApp.status == .requiresApproval ? "需要在“系统设置 → 通用 → 登录项”里允许" : nil
        } catch {
            loginMessage = "没有设置成功：\(error.localizedDescription)"
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    private struct ReadyClip: SpeechSynthesizer {
        let data: Data
        func synthesize(_ text: String, language: SpeechLanguage) async throws -> Data { data }
    }

    private static func sampleImage() -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 360, pixelsHigh: 100, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 360, height: 100).fill()
        ("OCR 测试 123" as NSString).draw(at: NSPoint(x: 30, y: 28), withAttributes: [
            .font: NSFont.systemFont(ofSize: 36), .foregroundColor: NSColor.black,
        ])
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:]) ?? Data()
    }
}
