import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ConfigStore()
    private let hud = HUD()
    private let hotKeys = HotKeyCenter()
    private let selector = RegionSelector()
    private lazy var reader = ReaderWindowController(store: store)
    private let result = ResultWindowController()
    private lazy var settings = SettingsModel(store: store)
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var menuItems: [HotKeyAction: NSMenuItem] = [:]
    private var recognition: Task<Void, Never>?
    private var observers: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeEditMenu()
        makeStatusItem()
        hotKeys.onPress = { [weak self] in self?.perform($0) }
        settings.onRecordingHotKey = { [weak self] recording in
            guard let self else { return }
            if recording { hotKeys.unregister() } else { registerHotKeys(store.config.hotKeys) }
        }
        store.$config.map(\.hotKeys).removeDuplicates()
            .sink { [weak self] in self?.registerHotKeys($0) }
            .store(in: &observers)
        reader.model.player.$state.removeDuplicates()
            .sink { [weak self] in self?.showReadingStatus($0) }
            .store(in: &observers)
        result.onCopy = { [weak self] in self?.showCopied() }
        if store.isFirstLaunch || store.config.ocr.apiKey.isEmpty { showSettings() }
    }

    // MARK: - 三个功能

    private func perform(_ action: HotKeyAction) {
        // 没有窗口时，快捷键是最顺手的停止方式。
        if action != .captureToClipboard, reader.isReadingWindowless { return stopReading() }
        switch action {
        case .captureToClipboard:
            let format = store.config.ocr.format
            capture(format: format) { [weak self] in self?.deliver($0, format: format) }
        case .captureToSpeech:
            // 先暂停，取消或失败时接着读。
            let player = reader.model.player
            let wasReading = player.state == .playing || player.state == .loading
            if wasReading { player.togglePause() }
            capture(format: .markdown, onCancel: {
                if wasReading, player.state == .paused { player.togglePause() }
            }, then: { [weak self] text in
                self?.hud.hide()
                self?.read(text, title: "截图朗读", for: action)
            })
        case .speakClipboard:
            speakClipboard()
        }
    }

    private func deliver(_ text: String, format: OCRFormat) {
        // 直接复制时也留一份，之后能从菜单里打开校对。
        result.update(text, format: format)
        if store.config.opensWindow(for: .captureToClipboard) {
            hud.hide()
            result.open()
        } else {
            NSPasteboard.general.setText(text)
            showCopied()
        }
    }

    private func showCopied() { hud.show("已复制到剪贴板", style: .success) }

    private func capture(format: OCRFormat, onCancel: @escaping () -> Void = {}, then deliver: @escaping (String) -> Void) {
        guard !selector.isActive else { return onCancel() }
        // 识别中再按一次就取消，接口卡住时不用干等。
        if let recognition {
            recognition.cancel()
            self.recognition = nil
            hud.allowsReading = true
            hud.show("已取消识别", style: .success)
            return onCancel()
        }
        guard !store.config.ocr.apiKey.trimmed.isEmpty else {
            hud.show("请先填写 OCR 的 API Key", style: .failure)
            settings.page = .ocr
            showSettings()
            return onCancel()
        }
        guard ensureScreenPermission() else { return onCancel() }
        hud.allowsReading = false
        hud.hide()
        let client = OCRClient(config: store.config.ocr)
        Task {
            guard let region = await selector.select() else {
                hud.allowsReading = true
                return onCancel()
            }
            recognition = Task {
                do {
                    let png = try await ScreenCapturer.png(of: region)
                    try Task.checkCancellation()
                    hud.show("正在识别…再按一次快捷键取消", style: .progress)
                    let text = try await client.recognize(png: png, format: format)
                    try Task.checkCancellation()
                    recognition = nil
                    hud.allowsReading = true
                    deliver(text)
                } catch {
                    if Task.isCancelled { return onCancel() }
                    recognition = nil
                    hud.allowsReading = true
                    hud.show("截图识别失败：\(error.localizedDescription)", style: .failure)
                    onCancel()
                }
            }
        }
    }

    private func speakClipboard() {
        let pasteboard = NSPasteboard.general
        // 密码管理器会给复制的密码打上这个标记。
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        if pasteboard.types?.contains(concealed) == true {
            return hud.show("剪贴板内容被标记为机密，不朗读", style: .failure)
        }
        guard let text = pasteboard.string(forType: .string)?.trimmed, !text.isEmpty else {
            return hud.show("剪贴板里没有文字", style: .failure)
        }
        read(text, title: "朗读剪贴板", for: .speakClipboard)
    }

    // MARK: - 没有窗口的朗读

    private func read(_ text: String, title: String, for action: HotKeyAction) {
        reader.read(text, title: title, opensWindow: store.config.opensWindow(for: action))
        if reader.isWindowless, let notice = reader.model.notice {
            hud.show(notice, style: .failure, source: .reading)
        }
    }

    @objc private func stopReading() {
        reader.model.close()
        // 正在截图或识别时不提示，免得识别完才冒出来。
        if hud.allowsReading { hud.show("已停止朗读", style: .success, source: .reading) }
    }

    private func showReadingStatus(_ state: SpeechPlayer.State) {
        guard reader.isWindowless else { return hud.hide(.reading) }
        switch state {
        case .loading: hud.show("正在合成…", style: .progress, source: .reading)
        case .failed(let message): hud.show("朗读失败：\(message)", style: .failure, source: .reading)
        case .idle, .playing, .paused: hud.hide(.reading)
        case .finished:
            hud.hide(.reading)
            // 没有窗口就没法重播，不留着音频。
            Task {
                if reader.isWindowless, reader.model.player.state == .finished { reader.model.close() }
            }
        }
    }

    private func ensureScreenPermission() -> Bool {
        if ScreenCapturer.hasPermission || ScreenCapturer.requestPermission() { return true }
        let asked = "HasAskedScreenPermission"
        // 第一次只显示系统的授权窗口，避免两个窗口叠在一起。
        guard UserDefaults.standard.bool(forKey: asked) else {
            UserDefaults.standard.set(true, forKey: asked)
            return false
        }
        let alert = NSAlert()
        alert.messageText = "需要屏幕录制权限"
        alert.informativeText = "请在“系统设置 → 隐私与安全性 → 录屏与系统录音”里打开 SnapAloud，然后重新打开应用。"
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { ScreenCapturer.openPermissionSettings() }
        return false
    }

    // MARK: - 快捷键和菜单

    private func registerHotKeys(_ configured: [String: HotKey]) {
        let failed = hotKeys.register(configured)
        for action in HotKeyAction.allCases {
            let title = configured[action.rawValue]?.title ?? ""
            menuItems[action]?.title = "\(action.title)    \(title)"
        }
        settings.hotKeyMessage = failed.isEmpty ? nil
            : "没有注册成功：\(failed.map(\.title).joined(separator: "、"))，请换一个组合"
        if !failed.isEmpty { hud.show(settings.hotKeyMessage!, style: .failure) }
    }

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: "SnapAloud")
        let menu = NSMenu()
        for (index, action) in HotKeyAction.allCases.enumerated() {
            let menuItem = NSMenuItem(title: action.title, action: #selector(menuAction(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.tag = index
            menu.addItem(menuItem)
            menuItems[action] = menuItem
        }
        func add(_ title: String, _ action: Selector) {
            let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
            menuItem.target = self
            menu.addItem(menuItem)
        }
        menu.addItem(.separator())
        add("停止朗读", #selector(stopReading))
        add("重新打开上次识别结果", #selector(reopenResult))
        menu.addItem(.separator())
        add("设置…", #selector(showSettings))
        menu.addItem(NSMenuItem(title: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        item.menu = menu
        statusItem = item
    }

    @objc private func menuAction(_ sender: NSMenuItem) {
        perform(HotKeyAction.allCases[sender.tag])
    }

    @objc private func reopenResult() { result.open() }

    /// 菜单栏应用没有可见的主菜单，但输入框里的 ⌘C、⌘V 要靠它才能用。
    private func makeEditMenu() -> NSMenu {
        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let main = NSMenu()
        main.addItem(NSMenuItem()) // 第一项固定是应用菜单
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }

    @objc private func showSettings() {
        let window = settingsWindow ?? SettingsView.makeWindow(store: store, model: settings)
        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil) // 否则一打开就全选第一个输入框
    }

    /// 应用已在运行时再次打开它，显示设置窗口。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showSettings() }
        return false
    }
}

extension AppDelegate: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(stopReading): return reader.isReadingWindowless
        case #selector(reopenResult): return result.model.version > 0
        default: return true
        }
    }
}
