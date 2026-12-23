import SwiftUI

struct ResultView: View {
    @ObservedObject var model: ResultModel
    let onCopyAndClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HSplitView {
                CodeEditor(text: $model.text, version: model.version, isReplacementUndoable: model.isReplacementUndoable,
                           registerUndo: model.registerFormatUndo)
                    .frame(minWidth: 220, maxWidth: .infinity, maxHeight: .infinity)
                if model.format.hasPreview {
                    MarkdownWebView(document: model.preview, version: model.version)
                        .frame(minWidth: 220, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Rectangle().fill(.line).frame(height: 1)
            controls
        }
        .frame(minWidth: 520, minHeight: 260)
        .background(.surface)
        .tint(.accent)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Text(model.format.title)
                .font(.system(size: 13))
                .foregroundStyle(.muted)
                .help(model.format.hasPreview ? "预览用来检查公式和结构，不代表 LaTeX 能编译通过" : "")
            Spacer(minLength: 8)
            Group {
                Button(model.justCopied ? "已复制" : "复制") { model.copy() }
                    .buttonStyle(ThemeButtonStyle())
                Button("复制并关闭  ⌘↩", action: onCopyAndClose)
                    .buttonStyle(ThemeButtonStyle(isPrimary: true))
                    .keyboardShortcut(.return, modifiers: .command)
            }
            .disabled(model.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(.sidebar)
    }
}
