import AppKit
import Foundation

@MainActor
final class ReaderModel: ObservableObject {
    @Published private(set) var document = ReadingDocument(source: "")
    @Published private(set) var notice: String?
    @Published var isEditing = false
    @Published var draft = ""
    @Published private(set) var justCopied = false

    let player = SpeechPlayer()
    private let store: ConfigStore

    init(store: ConfigStore) {
        self.store = store
    }

    func read(_ text: String) {
        document = ReadingDocument(source: text)
        isEditing = false
        justCopied = false
        let config = store.config
        let segments = document.segments(limits: config.formulaLimits)
        if segments.isEmpty {
            player.stop()
            notice = "没有可朗读的文字"
        } else {
            notice = nil
            player.play(segments, using: config.makeSynthesizer())
        }
    }

    func beginEditing() {
        draft = document.source
        isEditing = true
    }

    func readDraft() {
        let text = draft.trimmed
        if !text.isEmpty { read(text) }
    }

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(isEditing ? draft : document.source, forType: .string)
        justCopied = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            justCopied = false
        }
    }

    func close() {
        player.stop()
        isEditing = false
    }
}
