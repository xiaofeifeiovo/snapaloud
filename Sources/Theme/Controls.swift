import SwiftUI

/// 主按钮是蓝底白字，其余是白底描边。
struct ThemeButtonStyle: ButtonStyle {
    var isPrimary = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isPrimary ? Color.white : .ink)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(isPrimary ? Color.accentFill : .surface, in: RoundedRectangle(cornerRadius: 7))
            .overlay { if !isPrimary { RoundedRectangle(cornerRadius: 7).strokeBorder(.line) } }
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

/// 只有图标的按钮，说明文字用于悬停提示和旁白。
struct IconButton: View {
    let title: String
    let symbol: String
    var isHighlighted = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isHighlighted || (isHovered && isEnabled) ? Color.accent : .muted)
                .frame(width: 32, height: 32)
                .background(isHovered && isEnabled ? Color.wash : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// 输入框，右侧可以放附加按钮。
struct ThemeField<Accessory: View>: View {
    let label: String
    @Binding var text: String
    var isSecure = false
    @ViewBuilder var accessory: Accessory

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if isSecure { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(.ink)
            .focused($isFocused)
            .accessibilityLabel(label)
            accessory
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(.surface, in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(isFocused ? Color.accent : .line, lineWidth: isFocused ? 1.5 : 1) }
    }
}

extension ThemeField where Accessory == EmptyView {
    init(label: String, text: Binding<String>, isSecure: Bool = false) {
        self.init(label: label, text: text, isSecure: isSecure) { EmptyView() }
    }
}

/// 几选一。系统的分段控件不跟随主题色，所以自己画。
struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(isSelected ? Color.accent : .muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background(isSelected ? Color.wash : .clear, in: RoundedRectangle(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 32)
        .background(.surface, in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.line) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
