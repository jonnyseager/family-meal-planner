// Generated from design/tokens.json by design/gen-swift-tokens.ts. Do not edit.
import SwiftUI
import UIKit

enum Palette {
    static let background = dynamic(0xF4EFE6, 0x17140F)
    static let card = dynamic(0xFFFFFF, 0x221D17)
    static let soft = dynamic(0xEAE3D6, 0x2A241D)
    static let line = dynamic(0xE4DCCD, 0x352E26)
    static let ink = dynamic(0x23201E, 0xF1ECE3)
    static let mute = dynamic(0x5E564E, 0xB3AA9E)
    static let brand = dynamic(0x1E3F2E, 0x8FC7A5)
    static let onBrand = dynamic(0xFFFFFF, 0x17140F)
    static let accentText = dynamic(0xA94C1C, 0xF0915C)
    static let terracotta = dynamic(0xD4652A, 0xE07A40)
    static let danger = dynamic(0xB3261E, 0xFF8A80)
    static let track = dynamic(0xD9D0C0, 0x3A3229)
    static let plateRing = dynamic(0xFFFFFF, 0xF1ECE3)
    static let shadow = dynamic(0x3A2C1E, 0x000000)
    static let person1 = dynamic(0x1E3F2E, 0x8FC7A5)
    static let person2 = dynamic(0xDC6E33, 0xF0915C)
    static let person3 = dynamic(0x3E6B73, 0x8DBCC4)
    static let person4 = dynamic(0xB8862B, 0xE2B860)
    static let person5 = dynamic(0x7A4B5E, 0xD4A3B6)
    static let person6 = dynamic(0x5B7F3A, 0xAACB86)
    static let person7 = dynamic(0x9C4A2E, 0xE89C7E)
    static let person8 = dynamic(0x4A5A8C, 0xA9B6E0)
    static let onPersonLight = dynamic(0xFFFFFF, 0x17140F)
    static let onPersonDark = dynamic(0x23201E, 0x17140F)

    /// Person colours in family order.
    static let people: [Color] = [person1, person2, person3, person4, person5, person6, person7, person8]

    /// Text colour for an initial on `people[index]`. Indexes wrap.
    static func onPerson(_ index: Int) -> Color {
        let count = people.count
        return [1, 3].contains((index % count + count) % count) ? onPersonDark : onPersonLight
    }

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { uiColor($0.userInterfaceStyle == .dark ? dark : light) })
    }

    private static func uiColor(_ rgb: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum Radius {
    static let card: CGFloat = 20
    static let hero: CGFloat = 24
    static let chip: CGFloat = 12
    static let tabBar: CGFloat = 31
    static let sheet: CGFloat = 28
    static let panel: CGFloat = 32
    static let codeBox: CGFloat = 14
}

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}
