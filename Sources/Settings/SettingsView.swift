import SwiftUI

struct SettingsView: View {
    static let size = NSSize(width: 660, height: 430)

    @ObservedObject var store: ConfigStore
    @ObservedObject var model: SettingsModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.page.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, model.page == .ocr || model.page == .speech ? 20 : 7)
                page
                Spacer(minLength: 12)
                if let error = store.saveError { MessageText(error, isError: true) }
            }
            .padding(.horizontal, 32)
            .padding(.top, 34)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.surface)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .tint(.accent)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(SettingsPage.allCases, id: \.self) { page in
                SidebarItem(page: page, isSelected: page == model.page) { model.page = page }
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 52) // 给红绿灯按钮留位置
        .frame(width: 168)
        .background(.sidebar)
    }

    @ViewBuilder private var page: some View {
        switch model.page {
        case .ocr: ocrPage
        case .speech: speechPage
        case .features: featurePage
        case .general: generalPage
        }
    }

    private var ocrPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            Row("Base URL") { ThemeField(label: "Base URL", text: $store.config.ocr.baseURL) }
            Row("API Key") { ThemeField(label: "API Key", text: $store.config.ocr.apiKey, isSecure: true) }
            Row("模型", note: "需要支持图片输入的 OpenAI 兼容接口。") {
                ThemeField(label: "模型", text: $store.config.ocr.model)
            }
            Row("输出格式", note: "只影响“截图识别”，截图朗读固定用 Markdown。") {
                SegmentedChoice(label: "输出格式", options: OCRFormat.allCases.map { ($0, $0.title) },
                                selection: $store.config.ocr.format)
            }
            TestRow(title: "测试识别", result: model.ocrTest) { model.testOCR() }
        }
    }

    private var speechPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            Row("服务") {
                SegmentedChoice(label: "服务", options: SpeechService.allCases.map { ($0, $0.title) },
                                selection: $store.config.speechService)
            }
            if store.config.speechService == .qwen {
                Row("API Key") { ThemeField(label: "API Key", text: $store.config.qwen.apiKey, isSecure: true) }
                Row("模型") { ThemeField(label: "模型", text: $store.config.qwen.model) }
                Row("音色", note: qwenVoiceNote) {
                    ThemeField(label: "音色", text: $store.config.qwen.voice) {
                        VoiceMenu(voices: QwenVoice.all.map { ($0.id, "\($0.name) \($0.id)：\($0.detail)") },
                                  selection: $store.config.qwen.voice)
                    }
                }
            } else {
                Row("Base URL") { ThemeField(label: "Base URL", text: $store.config.openAI.baseURL) }
                Row("API Key") { ThemeField(label: "API Key", text: $store.config.openAI.apiKey, isSecure: true) }
                Row("模型") { ThemeField(label: "模型", text: $store.config.openAI.model) }
                Row("音色", note: model.voicesMessage ?? "使用 /audio/speech 接口。") {
                    ThemeField(label: "音色", text: $store.config.openAI.voice) {
                        if model.voices.isEmpty {
                            Button("读取列表") { model.loadVoices() }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.accent)
                        } else {
                            VoiceMenu(voices: model.voices.map { ($0, $0) }, selection: $store.config.openAI.voice)
                        }
                    }
                }
                .onChange(of: store.config.openAI.model) {
                    model.voices = []
                    model.voicesMessage = nil
                }
            }
            TestRow(title: "试听", result: model.speechTest) { model.testSpeech() }
        }
    }

    private var qwenVoiceNote: String {
        guard let voice = QwenVoice.all.first(where: { $0.id == store.config.qwen.voice }) else { return "可以从右侧列表里选。" }
        return "\(voice.name)：\(voice.detail)"
    }

    private var featurePage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("弹出窗口")
                .font(.system(size: 12))
                .foregroundStyle(.muted)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHidden(true) // 开关自己带了标签
            ForEach(HotKeyAction.allCases, id: \.self) { action in
                SettingLine(action.title, note: action.summary(opensWindow: store.config.opensWindow(for: action))) {
                    HotKeyRecorder(hotKey: store.config.hotKeys[action.rawValue] ?? HotKeyAction.defaults[action.rawValue]!,
                                   onRecordingChanged: { model.onRecordingHotKey?($0) },
                                   onRecord: { model.setHotKey($0, for: action) })
                        .fixedSize()
                    Toggle("\(action.title)弹出窗口", isOn: Binding(
                        get: { store.config.opensWindow(for: action) },
                        set: { store.config.showsWindow[action.rawValue] = $0 }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .frame(width: 48, alignment: .trailing)
                }
            }
            HStack(alignment: .center, spacing: 12) {
                Button("恢复默认快捷键") {
                    model.hotKeyMessage = nil
                    store.config.hotKeys = HotKeyAction.defaults
                }
                .buttonStyle(ThemeButtonStyle())
                if let message = model.hotKeyMessage {
                    MessageText(message, isError: true)
                } else {
                    MessageText("点一下组合就能改，需要包含 ⌘ 或 ⌃，按 Esc 取消。")
                }
            }
            .padding(.top, 20)
        }
    }

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingLine("开机自动启动", note: model.loginMessage, isError: true) {
                Toggle("开机自动启动", isOn: Binding(get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            SettingLine("中文段落里的公式", note: "转成口语后不超过这个长度就读，否则换成停顿。") {
                LimitStepper(label: "中文段落里的公式", unit: "个字", value: $store.config.chineseFormulaLimit, range: 1...60)
            }
            SettingLine("英文段落里的公式", note: "规则同上，按单词数计算。") {
                LimitStepper(label: "英文段落里的公式", unit: "个词", value: $store.config.englishFormulaLimit, range: 1...40)
            }
        }
    }
}

extension SettingsView {
    @MainActor
    static func makeWindow(store: ConfigStore, model: SettingsModel) -> NSWindow {
        let controller = NSHostingController(rootView: SettingsView(store: store, model: model))
        controller.safeAreaRegions = [] // 内容铺到标题栏下面
        let window = NSWindow(contentViewController: controller)
        window.title = "SnapAloud 设置"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = Theme.surface
        window.isReleasedWhenClosed = false
        window.setContentSize(size)
        window.center()
        return window
    }
}

private struct SidebarItem: View {
    let page: SettingsPage
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: page.symbol).font(.system(size: 13, weight: .medium)).frame(width: 18)
                Text(page.title).font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? Color.accent : .muted)
            .padding(.horizontal, 9)
            .frame(height: 32)
            .background(isSelected ? Color.wash : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private let labelWidth: CGFloat = 76

/// 左边是标签，右边是输入控件，说明写在控件下面。
private struct Row<Content: View>: View {
    let title: String
    let note: String?
    let content: Content

    init(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(.muted)
                .frame(width: labelWidth, height: 32, alignment: .leading)
                .accessibilityHidden(true) // 控件自己带了标签
            VStack(alignment: .leading, spacing: 5) {
                content
                if let note { MessageText(note) }
            }
        }
    }
}

/// 整行一个设置项，行间用细线分开。
private struct SettingLine<Control: View>: View {
    let title: String
    let note: String?
    let isError: Bool
    let control: Control

    init(_ title: String, note: String?, isError: Bool = false, @ViewBuilder control: () -> Control) {
        self.title = title
        self.note = note
        self.isError = isError
        self.control = control()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(.ink)
                    if let note { MessageText(note, isError: isError) }
                }
                Spacer(minLength: 0)
                control
            }
            .padding(.vertical, 13)
            Rectangle().fill(.line).frame(height: 1)
        }
    }
}

private struct MessageText: View {
    let text: String
    let isError: Bool

    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(isError ? Color.danger : .muted)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .help(text)
    }
}

private struct TestRow: View {
    let title: String
    let result: SettingsModel.TestResult
    let action: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(title, action: action)
                .buttonStyle(ThemeButtonStyle(isPrimary: true))
                .disabled(result == .running)
            switch result {
            case .none: EmptyView()
            case .running: ProgressView().controlSize(.small)
            case .success(let text): MessageText(text)
            case .failure(let text): MessageText(text, isError: true)
            }
        }
        .padding(.leading, labelWidth)
        .padding(.top, 8)
    }
}

private struct VoiceMenu: View {
    let voices: [(id: String, title: String)]
    @Binding var selection: String

    var body: some View {
        Menu {
            Picker("音色", selection: $selection) {
                ForEach(voices, id: \.id) { Text($0.title).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .foregroundStyle(.accent)
        .fixedSize()
        .help("选择音色")
        .accessibilityLabel("选择音色")
    }
}

private struct LimitStepper: View {
    let label: String
    let unit: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 8) {
            Text("\(value) \(unit)").font(.system(size: 13)).monospacedDigit().foregroundStyle(.ink)
            Stepper(label, value: $value, in: range).labelsHidden()
        }
    }
}
