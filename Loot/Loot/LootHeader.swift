//
//  LootHeader.swift
//  Loot
//

import SwiftUI

/// Black bar at the top of every screen. Same height on every screen, with the
/// app icon, the screen title, and an optional trailing control.
struct LootHeader<Trailing: View>: View {
    let title: String
    let titleSize: CGFloat
    let trailing: Trailing

    /// The chest sits in the lower half of the icon image, so it's nudged up to line up with the title.
    /// Adjust this value if the chest and the title still look misaligned.
    private let chestLift: CGFloat = -7

    init(title: String, titleSize: CGFloat = 42, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.titleSize = titleSize
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            LootChestLogo(size: 48)
                .offset(y: chestLift)
            Text(title)
                .font(.display(titleSize))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 8)
            trailing
        }
        .frame(height: 56)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity)
        .background(LootHeaderShape().fill(Color.black).ignoresSafeArea(edges: .top))
    }
}

extension LootHeader where Trailing == EmptyView {
    init(title: String, titleSize: CGFloat = 42) {
        self.init(title: title, titleSize: titleSize) { EmptyView() }
    }
}

/// Rectangle whose bottom corners sit higher than its center.
struct LootHeaderShape: Shape {
    var dip: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - dip))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - dip),
            control: CGPoint(x: rect.midX, y: rect.maxY + dip)
        )
        path.closeSubpath()
        return path
    }
}
