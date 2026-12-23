import AppKit
import Foundation

/// 最近一次“截图识别”的结果。只留在内存里，窗口关闭后还能重新打开。
@MainActor
final class ResultModel: ObservableObject {
    @Published var text = "" {
        didSet { if text != oldValue { schedulePreview() } }
    }
    @Published private(set) var preview = ReadingDocument(source: "")
    @Published private(set) var format = OCRFormat.latex
    /// 每次识别加一，0 表示还没有结果。
    @Published private(set) var version = 0
    @Published private(set) var justCopied = false
    private(set) var isReplacementUndoable = false

    private var replacedFormat = OCRFormat.latex
    private weak var undoManager: UndoManager?
    private var refresh: Task<Void, Never>?
    private var copied: Task<Void, Never>?

    var isEmpty: Bool { text.trimmed.isEmpty }

    func replace(with text: String, format: OCRFormat, isUndoable: Bool) {
        replacedFormat = self.format
        self.format = format
        self.text = text
        isReplacementUndoable = isUndoable
        version += 1
        updatePreview()
    }

    /// 用 ⌘Z 找回旧内容时，格式也要一起换回去，否则预览会按错的格式显示。
    func registerFormatUndo(in undoManager: UndoManager) {
        self.undoManager = undoManager
        registerUndo(restoring: replacedFormat)
    }

    private func registerUndo(restoring format: OCRFormat) {
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.registerUndo(restoring: model.format)
                model.format = format
                model.updatePreview()
            }
        }
    }

    func copy() {
        NSPasteboard.general.setText(text)
        justCopied = true
        copied?.cancel()
        copied = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled { justCopied = false }
        }
    }

    /// 停止输入一小会儿再刷新，避免半截公式不停闪烁。
    private func schedulePreview() {
        refresh?.cancel()
        refresh = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if !Task.isCancelled { updatePreview() }
        }
    }

    private func updatePreview() {
        refresh?.cancel()
        guard format.hasPreview else { return }
        preview = ReadingDocument(source: text, purpose: .proofreading(isMarkdown: format == .markdown))
    }
}
