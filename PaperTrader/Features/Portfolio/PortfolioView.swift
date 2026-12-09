//
//  PortfolioView.swift
//  PaperTrader
//

import SwiftUI

/// Placeholder: filled in when the Portfolio screen is built.
struct PortfolioView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Portfolio", systemImage: "wallet.pass", description: Text("Balances and total value"))
                .navigationTitle("Portfolio")
        }
    }
}

#Preview {
    PortfolioView()
}
