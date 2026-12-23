import SwiftUI

struct ReaderView: View {
    @ObservedObject var model: ReaderModel

    var body: some View {
        VStack(spacing: 0) {
            if model.isEditing {
                TextEditor(text: $model.draft)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(.ink)
                    .lineSpacing(5)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 23)
                    .padding(.top, 8)
                    .background(.surface)
            } else {
                MarkdownWebView(document: model.document)
            }
            ReaderControls(model: model, player: model.player)
        }
        .frame(minWidth: 380, minHeight: 240)
        .background(.surface)
        .tint(.accent)
    }
}

private struct ReaderControls: View {
    @ObservedObject var model: ReaderModel
    @ObservedObject var player: SpeechPlayer

    var body: some View {
        VStack(spacing: 0) {
            ProgressLine(player: player)
            HStack(spacing: 12) {
                PlayButton(player: player)
                status.font(.system(size: 13)).foregroundStyle(.muted)
                Spacer(minLength: 8)
                HStack(spacing: 2) {
                    IconButton(title: model.justCopied ? "已复制" : "复制原文",
                               symbol: model.justCopied ? "checkmark" : "doc.on.doc",
                               isHighlighted: model.justCopied) { model.copy() }
                    if !model.isEditing {
                        IconButton(title: "从头重播", symbol: "arrow.counterclockwise") { player.replay() }
                            .disabled(player.state == .idle)
                        IconButton(title: "编辑文字", symbol: "square.and.pencil") { model.beginEditing() }
                    }
                }
                if model.isEditing {
                    Button("取消") { model.isEditing = false }.buttonStyle(ThemeButtonStyle())
                    Button("重读") { model.readDraft() }
                        .buttonStyle(ThemeButtonStyle(isPrimary: true))
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(model.draft.trimmed.isEmpty)
                        .help("⌘↩")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
        }
        .background(.sidebar)
    }

    @ViewBuilder private var status: some View {
        if let notice = model.notice {
            Text(notice)
        } else {
            switch player.state {
            case .idle: EmptyView()
            case .loading: Text("正在合成\(position)").monospacedDigit()
            case .playing: Text("正在朗读\(position)").monospacedDigit()
            case .paused: Text("已暂停\(position)").monospacedDigit()
            case .finished: Text("读完了")
            case .failed(let message):
                Text(message).font(.system(size: 12)).foregroundStyle(.danger).lineLimit(2).help(message).textSelection(.enabled)
            }
        }
    }

    private var position: String { player.totalCount > 1 ? "  \(player.currentNumber) / \(player.totalCount)" : "" }
}

/// 主按钮：播放、暂停、失败后重试。合成时外圈转动。
private struct PlayButton: View {
    @ObservedObject var player: SpeechPlayer

    var body: some View {
        Button(action: act) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.accentFill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .overlay { if player.state == .loading { SpinningRing().allowsHitTesting(false) } }
        .disabled(player.state == .idle)
        .opacity(player.state == .idle ? 0.4 : 1)
        .help(title)
        .accessibilityLabel(title)
    }

    private func act() {
        if case .failed = player.state { player.retry() } else { player.togglePause() }
    }

    private var symbol: String {
        switch player.state {
        case .failed: return "arrow.clockwise"
        case .playing, .loading: return "pause.fill"
        case .idle, .paused, .finished: return "play.fill"
        }
    }

    private var title: String {
        switch player.state {
        case .failed: return "重试"
        case .playing, .loading: return "暂停"
        case .paused: return "继续"
        case .idle, .finished: return "播放"
        }
    }
}

private struct SpinningRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            Circle()
                .trim(from: 0, to: 0.28)
                .stroke(.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(turn * 360))
                .padding(-3.5)
        }
    }
}

/// 控制栏顶上的朗读进度。
private struct ProgressLine: View {
    @ObservedObject var player: SpeechPlayer

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: player.state != .playing)) { _ in
            GeometryReader { area in
                Rectangle().fill(.line)
                Rectangle().fill(.accent).frame(width: area.size.width * player.progress)
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}
