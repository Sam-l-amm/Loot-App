//
//  Theme.swift
//  Loot
//

import SwiftUI

enum Theme {
    static let accent = Color(red: 0.10, green: 0.62, blue: 0.36)
    static let border = Color.black.opacity(0.08)
    static let delete = Color(red: 0.91, green: 0.32, blue: 0.29)
}

extension Font {
    /// Afacad SemiBold for titles, section headers, and key words.
    /// If the PostScript name doesn't match the font file, SwiftUI silently uses the system font.
    static func display(_ size: CGFloat) -> Font {
        .custom("Afacad-SemiBold", size: size)
    }
}

struct LootCard: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .background(shape.fill(Color.white))
            .overlay(shape.strokeBorder(Theme.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 3)
    }
}

extension View {
    func lootCard() -> some View {
        modifier(LootCard())
    }
}
