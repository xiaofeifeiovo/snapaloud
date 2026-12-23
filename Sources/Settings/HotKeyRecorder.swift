import Carbon.HIToolbox
import SwiftUI

struct HotKeyRecorder: NSViewRepresentable {
    let hotKey: HotKey
    /// 录制期间要先停用全局快捷键，否则按下现有组合会直接触发。
    let onRecordingChanged: (Bool) -> Void
    let onRecord: (HotKey) -> Void

    func makeNSView(context: Context) -> RecorderButton {
        let button = RecorderButton(title: "", target: nil, action: nil)
        button.isBordered = false
        button.toolTip = "点一下，再按新的组合"
        button.target = button
        button.action = #selector(RecorderButton.toggleRecording)
        return button
    }

    func updateNSView(_ button: RecorderButton, context: Context) {
        button.hotKey = hotKey
        button.onRecordingChanged = onRecordingChanged
        button.onRecord = onRecord
        button.refresh()
    }

    static func dismantleNSView(_ button: RecorderButton, coordinator: ()) {
        button.endRecording()
    }
}

final class RecorderButton: NSButton {
    var hotKey: HotKey?
    var onRecordingChanged: ((Bool) -> Void)?
    var onRecord: ((HotKey) -> Void)?
    private var isRecording = false

    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: max(150, capsWidth), height: Cap.height)
    }

    func refresh() {
        title = isRecording ? "请按快捷键…" : hotKey?.title ?? "未设置" // 旁白读的是 title
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    // MARK: - 外观：平时是一排键帽，录制时是蓝色输入框

    private enum Cap {
        static let height: CGFloat = 28
        static let spacing: CGFloat = 5
        static let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        static func width(of key: String) -> CGFloat {
            max(height, ceil((key as NSString).size(withAttributes: [.font: font]).width) + 16)
        }
    }

    private var caps: [String] { hotKey?.keys ?? ["未设置"] }
    private var capsWidth: CGFloat {
        caps.map(Cap.width).reduce(0, +) + CGFloat(caps.count - 1) * Cap.spacing
    }

    override func draw(_ dirtyRect: NSRect) {
        if isRecording {
            draw(title, in: bounds, fill: Theme.wash, border: Theme.accent, text: Theme.accent)
            return
        }
        var x = bounds.maxX - capsWidth
        for key in caps {
            let width = Cap.width(of: key)
            draw(key, in: NSRect(x: x, y: bounds.minY, width: width, height: bounds.height),
                 fill: Theme.surface, border: isHighlighted ? Theme.accent : Theme.line, text: Theme.ink)
            x += width + Cap.spacing
        }
    }

    private func draw(_ text: String, in rect: NSRect, fill: NSColor, border: NSColor, text color: NSColor) {
        let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        fill.setFill()
        shape.fill()
        border.setStroke()
        shape.stroke()
        let label = NSAttributedString(string: text, attributes: [.font: Cap.font, .foregroundColor: color])
        let size = label.size()
        label.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill() }

    @objc func toggleRecording() {
        if isRecording { return endRecording() }
        isRecording = true
        window?.makeFirstResponder(self)
        onRecordingChanged?(true)
        refresh()
    }

    func endRecording() {
        guard isRecording else { return }
        isRecording = false
        onRecordingChanged?(false)
        refresh()
    }

    /// 切到别的应用或关闭窗口时，焦点不会变，要自己结束录制，否则全局快捷键一直停用。
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else { return endRecording() }
        for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(windowLostFocus), name: name, object: window)
        }
    }

    @objc private func windowLostFocus() { endRecording() }

    override func resignFirstResponder() -> Bool {
        endRecording()
        return super.resignFirstResponder()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        if isRecording { record(event) } else { super.keyDown(with: event) }
    }

    private func record(_ event: NSEvent) {
        let flags = event.modifierFlags
        if event.keyCode == 53, flags.intersection([.command, .control, .option]).isEmpty { return endRecording() }
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        // 至少要有 ⌘ 或 ⌃，否则会占用正常打字。
        guard flags.contains(.command) || flags.contains(.control) else {
            NSSound.beep()
            return
        }
        let recorded = HotKey(keyCode: UInt32(event.keyCode), modifiers: modifiers)
        endRecording()
        onRecord?(recorded)
    }
}
