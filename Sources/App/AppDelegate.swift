import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ConfigStore()
    private let hud = HUD()
    private let hotKeys = HotKeyCenter()
    private let selector = RegionSelector()
    private lazy var reader = ReaderWindowController(store: store)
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
        if store.isFirstLaunch || store.config.ocr.apiKey.isEmpty { showSettings() }
    }

    // MARK: - 三个功能

    private func perform(_ action: HotKeyAction) {
        switch action {
        case .captureToClipboard:
            capture(format: store.config.ocr.format) { [weak self] text in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                self?.hud.show("已复制到剪贴板", style: .success)
            }
        case .captureToSpeech:
            // 先暂停，取消或失败时接着读。
            let player = reader.model.player
            let wasReading = player.state == .playing || player.state == .loading
            if wasReading { player.togglePause() }
            capture(format: .markdown, onCancel: {
                if wasReading, player.state == .paused { player.togglePause() }
            }, then: { [weak self] text in
                self?.hud.hide()
                self?.reader.read(text, title: "截图朗读")
            })
        case .speakClipboard:
            speakClipboard()
        }
    }

    private func capture(format: OCRFormat, onCancel: @escaping () -> Void = {}, then deliver: @escaping (String) -> Void) {
        guard !selector.isActive else { return onCancel() }
        // 识别中再按一次就取消，接口卡住时不用干等。
        if let recognition {
            recognition.cancel()
            self.recognition = nil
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
        hud.hide()
        let client = OCRClient(config: store.config.ocr)
        Task {
            guard let region = await selector.select() else { return onCancel() }
            recognition = Task {
                do {
                    let png = try await ScreenCapturer.png(of: region)
                    try Task.checkCancellation()
                    hud.show("正在识别…再按一次快捷键取消", style: .progress)
                    let text = try await client.recognize(png: png, format: format)
                    try Task.checkCancellation()
                    recognition = nil
                    deliver(text)
                } catch {
                    if Task.isCancelled { return onCancel() }
                    recognition = nil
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
        reader.read(text, title: "朗读剪贴板")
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
        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "设置…", action: #selector(showSettings), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(NSMenuItem(title: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        item.menu = menu
        statusItem = item
    }

    @objc private func menuAction(_ sender: NSMenuItem) {
        perform(HotKeyAction.allCases[sender.tag])
    }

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
