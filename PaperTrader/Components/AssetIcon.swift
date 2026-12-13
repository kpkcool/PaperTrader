//
//  AssetIcon.swift
//  PaperTrader
//

import SwiftUI

/// The round coin badge for Bitcoin and US dollars, so every screen shows the same artwork for the
/// same asset. Decorative: the asset name is always written next to it.
struct AssetIcon: View {
    enum Asset {
        case bitcoin
        case usDollar
    }

    let asset: Asset
    var size: CGFloat = 40

    /// Grows with Dynamic Type, like the text beside it.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * scale * 0.45, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size * scale, height: size * scale)
            .background(
                LinearGradient(colors: colors, startPoint: .bottomLeading, endPoint: .topTrailing),
                in: Circle()
            )
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch asset {
        case .bitcoin: "bitcoinsign"
        case .usDollar: "dollarsign"
        }
    }

    /// Orange for bitcoin and teal for dollars. Green is kept for "gain", so the two never get confused.
    private var colors: [Color] {
        switch asset {
        case .bitcoin: [.orange, .yellow]
        case .usDollar: [.teal, .mint]
        }
    }
}
