//
//  RootView.swift
//  PaperTrader
//

import SwiftUI

enum AppTab: Hashable {
    case trade
    case portfolio
    case history
    case settings
}

/// The app's four tabs.
struct RootView: View {
    let container: AppContainer
    @State private var selectedTab: AppTab = .trade

    var body: some View {
        TabView(selection: $selectedTab) {
            TradeView()
                .tabItem { Label("Trade", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.trade)

            PortfolioView()
                .tabItem { Label("Portfolio", systemImage: "wallet.pass") }
                .tag(AppTab.portfolio)

            HistoryView()
                .tabItem { Label("History", systemImage: "list.bullet.rectangle") }
                .tag(AppTab.history)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
    }
}

#Preview {
    RootView(container: .preview())
}
