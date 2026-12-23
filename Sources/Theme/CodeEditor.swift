import AppKit
import SwiftUI

extension NSPasteboard {
    func setText(_ text: String) {
        clearContents()
        setString(text, forType: .string)
    }
}

/// 编辑代码用的输入框。SwiftUI 的 TextEditor 会自动替换引号和破折号，把代码改坏，所以自己封装。
struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    /// 编辑期间以输入框里的内容为准，只有它变了才用 text 整体替换，这样不会打断输入法。
    var version = 0
    /// 整体替换后能否用 ⌘Z 找回之前的内容。
    var isReplacementUndoable = false
    /// 整体替换时调用，把跟着内容一起变的状态登记到同一次撤销里。
    var registerUndo: (UndoManager) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text, version: version) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = CodeTextView(frame: .zero)
        view.delegate = context.coordinator
        view.isRichText = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.inlinePredictionType = .no
        view.smartInsertDeleteEnabled = false

        view.drawsBackground = false
        view.insertionPointColor = Theme.accent
        view.textContainerInset = NSSize(width: 23, height: 10) // 加上自带的 5，与预览的边距一致
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        view.isVerticallyResizable = true
        view.autoresizingMask = .width
        view.textContainer?.widthTracksTextView = true
        view.typingAttributes = Self.attributes
        view.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: Self.attributes))
        view.setSelectedRange(NSRange(location: 0, length: 0))

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = Theme.surface
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.text = $text
        guard coordinator.version != version, let view = scroll.documentView as? CodeTextView else { return }
        coordinator.version = version
        coordinator.replace(with: text, in: view, isUndoable: isReplacementUndoable, registerUndo: registerUndo)
    }

    private static let attributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 5
        return [.font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular),
                .foregroundColor: Theme.ink, .paragraphStyle: paragraph]
    }()

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var version: Int
        private let undoManager = UndoManager()
        private var isReplacing = false

        init(text: Binding<String>, version: Int) {
            self.text = text
            self.version = version
        }

        func undoManager(for view: NSTextView) -> UndoManager? { undoManager }

        func textDidChange(_ notification: Notification) {
            // 拼音还没选定时不算内容，等选完字再更新。
            guard !isReplacing, let view = notification.object as? NSTextView, !view.hasMarkedText() else { return }
            text.wrappedValue = view.string
        }

        func replace(with text: String, in view: NSTextView, isUndoable: Bool, registerUndo: (UndoManager) -> Void) {
            isReplacing = true
            defer { isReplacing = false }
            view.inputContext?.discardMarkedText()
            view.unmarkText()
            view.breakUndoCoalescing()
            undoManager.beginUndoGrouping()
            registerUndo(undoManager)
            let everything = NSRange(location: 0, length: (view.string as NSString).length)
            if view.shouldChangeText(in: everything, replacementString: text) {
                view.textStorage?.replaceCharacters(in: everything, with: NSAttributedString(string: text, attributes: CodeEditor.attributes))
                view.didChangeText()
            }
            undoManager.endUndoGrouping()
            view.breakUndoCoalescing()
            if !isUndoable { undoManager.removeAllActions() }
            view.setSelectedRange(NSRange(location: 0, length: 0))
            view.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
    }
}

private final class CodeTextView: NSTextView {
    /// 一显示出来就能直接打字。
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    /// Esc 关窗口由窗口自己处理。选字时传到这里的 Esc 不能再往上传，否则系统会关掉窗口。
    override func cancelOperation(_ sender: Any?) {}
}
