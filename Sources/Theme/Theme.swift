import AppKit
import SwiftUI

/// 全应用的配色。reader.css 里有同一套颜色，改动时两边一起改。
enum Theme {
    static let accent = NSColor.themed(light: 0x2459E0, dark: 0x7AA2FF)
    /// 蓝底白字的按钮，深色模式下比 accent 深，保证白字看得清。
    static let fill = NSColor.themed(light: 0x2459E0, dark: 0x3565E3)
    static let wash = NSColor.themed(light: 0xE8EFFE, dark: 0x1F2C4D)
    static let surface = NSColor.themed(light: 0xFFFFFF, dark: 0x171C27)
    static let sidebar = NSColor.themed(light: 0xF3F6FC, dark: 0x11151E)
    static let line = NSColor.themed(light: 0xD9E1F0, dark: 0x2E3850)
    static let ink = NSColor.themed(light: 0x17223B, dark: 0xE4EAF6)
    static let muted = NSColor.themed(light: 0x5A6985, dark: 0x93A1BC)
    static let danger = NSColor.themed(light: 0xC0322B, dark: 0xFF8F86)
}

extension NSColor {
    static func themed(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        }
    }
}

extension ShapeStyle where Self == Color {
    static var accent: Color { Color(nsColor: Theme.accent) }
    static var accentFill: Color { Color(nsColor: Theme.fill) }
    static var wash: Color { Color(nsColor: Theme.wash) }
    static var surface: Color { Color(nsColor: Theme.surface) }
    static var sidebar: Color { Color(nsColor: Theme.sidebar) }
    static var line: Color { Color(nsColor: Theme.line) }
    static var ink: Color { Color(nsColor: Theme.ink) }
    static var muted: Color { Color(nsColor: Theme.muted) }
    static var danger: Color { Color(nsColor: Theme.danger) }
}
