import Carbon.HIToolbox
import Foundation

/// 用 Carbon 注册全局快捷键，不需要辅助功能权限。
@MainActor
final class HotKeyCenter {
    var onPress: ((HotKeyAction) -> Void)?

    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x534E_4150 // "SNAP"

    /// 返回没有注册成功的动作。
    @discardableResult
    func register(_ hotKeys: [String: HotKey]) -> [HotKeyAction] {
        unregister()
        installHandler()
        var failed: [HotKeyAction] = []
        for (index, action) in HotKeyAction.allCases.enumerated() {
            guard let hotKey = hotKeys[action.rawValue] else { continue }
            var reference: EventHotKeyRef?
            let identifier = EventHotKeyID(signature: Self.signature, id: UInt32(index))
            let status = RegisterEventHotKey(hotKey.keyCode, hotKey.modifiers, identifier,
                                             GetApplicationEventTarget(), 0, &reference)
            if status == noErr, let reference { references.append(reference) } else { failed.append(action) }
        }
        return failed
    }

    func unregister() {
        references.forEach { UnregisterEventHotKey($0) }
        references = []
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            let actions = HotKeyAction.allCases
            guard status == noErr, Int(identifier.id) < actions.count else { return OSStatus(eventNotHandledErr) }
            let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in center.onPress?(actions[Int(identifier.id)]) }
            return noErr
        }, 1, &type, context, &handler)
    }
}

extension HotKey {
    var title: String { keys.joined() }

    /// 每个键帽上的文字，修饰键在前。
    var keys: [String] {
        let names = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return names.filter { modifiers & UInt32($0.0) != 0 }.map(\.1) + [Self.keyNames[Int(keyCode)] ?? "键\(keyCode)"]
    }

    static let keyNames: [Int: String] = {
        var names: [Int: String] = [
            kVK_Space: "空格", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
            kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
            kVK_ANSI_Slash: "/", kVK_ANSI_Backslash: "\\", kVK_ANSI_Grave: "`",
        ]
        let letters = [kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
                       kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
                       kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
                       kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
                       kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
                       kVK_ANSI_Z: "Z", kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
                       kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8",
                       kVK_ANSI_9: "9"]
        let functions = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                         kVK_F11, kVK_F12]
        names.merge(letters) { $1 }
        for (index, code) in functions.enumerated() { names[code] = "F\(index + 1)" }
        return names
    }()
}
