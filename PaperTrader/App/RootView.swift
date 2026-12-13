//
//  RootView.swift
//  PaperTrader
//

import Domain
import SwiftUI

enum AppTab: Hashable {
    case trade
    case portfolio
    case history
    case settings
}

/// The app's four tabs. Also starts the long-running work (market stream, portfolio load);
/// each `.task` is cancelled automatically if this view goes away.
struct RootView: View {
    let container: AppContainer
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedTab: AppTab = .trade
    @State private var tradeViewModel: TradeViewModel
    @State private var portfolioViewModel: PortfolioViewModel
    @State private var historyViewModel: HistoryViewModel
    @State private var settingsViewModel: SettingsViewModel

    init(container: AppContainer) {
        self.container = container
        _tradeViewModel = State(initialValue: TradeViewModel(
            market: container.marketStore, portfolio: container.portfolioStore
        ))
        _portfolioViewModel = State(initialValue: PortfolioViewModel(
            market: container.marketStore, portfolio: container.portfolioStore
        ))
        _historyViewModel = State(initialValue: HistoryViewModel(portfolio: container.portfolioStore))
        _settingsViewModel = State(initialValue: SettingsViewModel(
            portfolio: container.portfolioStore, isStorageUnavailable: container.storageError != nil
        ))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            TradeView(viewModel: tradeViewModel)
                .tabItem { Label(L10n.Tab.trade, systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.trade)

            PortfolioView(
                viewModel: portfolioViewModel,
                onTrade: { side in
                    tradeViewModel.side = side
                    tradeViewModel.sideChanged()
                    selectedTab = .trade
                },
                onShowHistory: { selectedTab = .history }
            )
                .tabItem { Label(L10n.Tab.portfolio, systemImage: "wallet.pass") }
                .tag(AppTab.portfolio)

            HistoryView(viewModel: historyViewModel, onStartTrading: { selectedTab = .trade })
                .tabItem { Label(L10n.Tab.history, systemImage: "list.bullet.rectangle") }
                .tag(AppTab.history)

            SettingsView(viewModel: settingsViewModel)
                .tabItem { Label(L10n.Tab.settings, systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .task { await container.portfolioStore.load() }
        .task { await container.marketStore.observe() }
        .task { await container.marketStore.tickNotice() }
        // Live data only while the app is in front: close the socket in the background (saves battery
        // and data), reconnect and reload the candles missed in the meantime when it comes back.
        // `.task(id:)` cancels the previous run when the phase changes, so these never pile up.
        .task(id: scenePhase) {
            switch scenePhase {
            case .active: await container.market.start()
            case .background: await container.market.stop()
            default: break  // .inactive (e.g. Control Center pulled down): keep streaming
            }
        }
    }
}

#Preview("Light") {
    RootView(container: .preview())
}

#Preview("Dark, large text") {
    RootView(container: .preview())
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.xxxLarge)
}
