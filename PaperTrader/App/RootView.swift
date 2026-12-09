//
//  RootView.swift
//  PaperTrader
//

import Domain
import SwiftUI

/// Temporary root screen that proves the app links PaperTraderCore.
/// Replaced by the TabView (Trade, Portfolio, History, Settings) in the UI step.
struct RootView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("PaperTrader")
                .font(.largeTitle.bold())
            Text("Starting balance: \(MoneyFormat.usd(Wallet.starting.usd))")
            Text("Starting BTC: \(MoneyFormat.btc(Wallet.starting.btc))")
        }
        .padding()
    }
}

#Preview {
    RootView()
}
