import AppKit

struct ScreenRegion {
    let displayID: CGDirectDisplayID
    /// 相对该显示器左上角的点坐标。
    let rect: CGRect
}

/// 在每个显示器上盖一层遮罩，拖动选择区域。Esc 或单击取消。
@MainActor
final class RegionSelector {
    private var windows: [NSWindow] = []
    private var continuation: CheckedContinuation<ScreenRegion?, Never>?

    var isActive: Bool { continuation != nil }

    func select() async -> ScreenRegion? {
        guard continuation == nil else { return nil }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            show()
        }
    }

    private func show() {
        for screen in NSScreen.screens {
            guard let displayID = screen.displayID else { continue }
            let window = SelectionWindow(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                         backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            window.level = .screenSaver
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            let view = SelectionView(frame: CGRect(origin: .zero, size: screen.frame.size))
            view.onFinish = { [weak self] rect in
                self?.finish(rect.map { ScreenRegion(displayID: displayID, rect: $0) })
            }
            window.contentView = view
            windows.append(window)
        }
        guard !windows.isEmpty else { return finish(nil) }
        windows.forEach { $0.orderFrontRegardless() }
        // 键盘焦点给鼠标所在的屏幕，这样 Esc 能取消。
        let key = windows.first { $0.frame.contains(NSEvent.mouseLocation) } ?? windows[0]
        key.makeKey()
        key.makeFirstResponder(key.contentView)
    }

    private func finish(_ region: ScreenRegion?) {
        guard let continuation else { return }
        self.continuation = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        continuation.resume(returning: region)
    }
}

private final class SelectionWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    var onFinish: ((CGRect?) -> Void)?
    private var start: CGPoint?
    private var end = CGPoint.zero

    // 与截屏接口一致，原点在左上角。
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    private var selection: CGRect? {
        guard let start else { return nil }
        return CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                      width: abs(end.x - start.x), height: abs(end.y - start.y))
            .intersection(bounds).integral
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        bounds.fill()
        guard let selection, !selection.isEmpty else { return }
        NSColor.clear.setFill()
        selection.fill(using: .clear)
        NSColor.controlAccentColor.setStroke()
        let border = NSBezierPath(rect: selection)
        border.lineWidth = 2
        border.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        end = start!
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        end = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        end = convert(event.locationInWindow, from: nil)
        let result = selection
        start = nil
        onFinish?(result.flatMap { $0.width >= 4 && $0.height >= 4 ? $0 : nil })
    }

    override func rightMouseDown(with event: NSEvent) { onFinish?(nil) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onFinish?(nil) }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
