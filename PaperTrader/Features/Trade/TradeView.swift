//
//  TradeView.swift
//  PaperTrader
//

import SwiftUI

/// Placeholder: filled in when the Trade screen is built.
struct TradeView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Trade", systemImage: "chart.line.uptrend.xyaxis", description: Text("Live price, chart and buy/sell"))
                .navigationTitle("Trade")
        }
    }
}

#Preview {
    TradeView()
}
