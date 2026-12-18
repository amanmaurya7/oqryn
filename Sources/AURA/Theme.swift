import AppKit
import SwiftUI

enum Appearance: String, CaseIterable, Identifiable {
    case light = "Light", dark = "Dark", system = "System"
    var id: String { rawValue }
    var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

enum Theme {
    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor:NSColor(name:nil) { appearance in
            let value = appearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed:CGFloat((value >> 16) & 255)/255,
                           green:CGFloat((value >> 8) & 255)/255,
                           blue:CGFloat(value & 255)/255,alpha:1)
        })
    }
    static let bg = adaptive(0xFAF9F5,0x262521)
    static let side = adaptive(0xF5F3EE,0x201F1C)
    static let card = adaptive(0xFFFFFF,0x302E29)
    static let selected = adaptive(0xE8E3DB,0x3D3933)
    static let bubble = adaptive(0xF1ECE4,0x38342E)
    static let line = adaptive(0xDCD7CE,0x49443C)
    static let ink = adaptive(0x292622,0xF1ECE2)
    static let muted = adaptive(0x6C665D,0xB3A99B)
    static let accent = adaptive(0xB6543D,0xD17B5E)
    static let accentSoft = accent.opacity(0.10)
}
