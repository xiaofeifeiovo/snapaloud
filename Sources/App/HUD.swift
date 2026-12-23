import AppKit
import SwiftUI

/// 屏幕下方的短提示。
@MainActor
final class HUD {
    enum Style { case progress, success, failure }
    /// 朗读提示只在没有朗读窗口时出现，让位给其他提示，并且各自只能收起自己的。
    enum Source: CaseIterable { case general, reading }

    /// 框选和识别期间不显示朗读提示，否则会被截进图里。
    var allowsReading = true {
        didSet { if allowsReading != oldValue { update() } }
    }

    private struct Message {
        let id = UUID()
        let text: String
        let style: Style
    }

    private var messages: [Source: Message] = [:]
    private var shownID: UUID?
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func show(_ text: String, style: Style, source: Source = .general) {
        messages[source] = Message(text: text, style: style)
        update()
    }

    func hide(_ source: Source = .general) {
        messages[source] = nil
        update()
    }

    private func update() {
        let source = Source.allCases.first { messages[$0] != nil && ($0 != .reading || allowsReading) }
        let message = source.flatMap { messages[$0] }
        guard message?.id != shownID else { return }
        shownID = message?.id
        hideTask?.cancel()
        guard let source, let message else {
            panel?.orderOut(nil)
            return
        }
        present(message)
        guard message.style != .progress else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: message.style == .success ? 1_600_000_000 : 4_000_000_000)
            if !Task.isCancelled { self?.hide(source) }
        }
    }

    private func present(_ message: Message) {
        let view = NSHostingView(rootView: HUDView(text: message.text, style: message.style))
        let size = view.fittingSize
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = view
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.minY + 90,
                                  width: size.width, height: size.height), display: true)
        }
        panel.orderFrontRegardless()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }
}

private struct HUDView: View {
    let text: String
    let style: HUD.Style

    /// 短提示按文字宽度显示，长提示固定宽度后换行。
    private var textWidth: CGFloat {
        let natural = (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width
        return min(420, ceil(natural) + 2)
    }

    var body: some View {
        HStack(spacing: 9) {
            switch style {
            case .progress: ProgressView().controlSize(.small).tint(.accent)
            case .success: Image(systemName: "checkmark.circle.fill").foregroundStyle(.accent)
            case .failure: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            Text(text).font(.system(size: 13)).lineLimit(6)
                .frame(width: textWidth, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(12)
    }
}
