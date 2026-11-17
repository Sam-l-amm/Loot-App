//
//  StoreMapPin.swift
//  Loot
//

import SwiftUI

/// Map pin showing the store's logo on a white tile.
struct StoreMapPin: View {
    let store: Store

    var body: some View {
        StoreLogoView(url: store.logoURL, size: 40)
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white)
            )
            .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
    }
}
