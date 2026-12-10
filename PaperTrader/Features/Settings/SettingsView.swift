//
//  SettingsView.swift
//  PaperTrader
//

import Domain
import SwiftUI

struct SettingsView: View {
    let viewModel: SettingsViewModel
    @State private var isConfirmingReset = false

    var body: some View {
        NavigationStack {
            Form {
                if viewModel.isStorageUnavailable {
                    Section {
                        Label("Your data couldn't be saved on this device. Trades will be lost when the app closes.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        isConfirmingReset = true
                    } label: {
                        HStack {
                            Label("Reset account", systemImage: "arrow.counterclockwise")
                                .foregroundStyle(.red)
                            if viewModel.isResetting {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(viewModel.isResetting || viewModel.portfolio.portfolio == nil)
                } header: {
                    Text("Account")
                } footer: {
                    Text(viewModel.resetMessage
                         ?? "Deletes all trades and sets your balance back to \(MoneyFormat.usd(Wallet.starting.usd)) and 0 BTC.")
                }

                Section {
                    LabeledContent("Market", value: "Bitcoin / US dollar")
                    LabeledContent("Provider", value: "Binance public market data")
                    LabeledContent("Candles", value: "1 minute")
                    LabeledContent("Hosts") {
                        VStack(alignment: .trailing) {
                            ForEach(viewModel.marketHosts, id: \.self) { Text($0) }
                        }
                        .font(.footnote)
                    }
                } header: {
                    Text("Data source")
                } footer: {
                    Text("Prices are live, but every trade is simulated on this device. No real money is used and no orders are sent. If a host is blocked in your region, the next one is used.")
                }

                Section("About") {
                    LabeledContent("Version", value: viewModel.appVersion)
                }
            }
            .navigationTitle("Settings")
            .onDisappear { viewModel.clearResetMessage() }
            .confirmationDialog("Reset account?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
                Button("Reset Account", role: .destructive) {
                    Task { await viewModel.resetAccount() }
                }
            } message: {
                Text("This deletes all your trades and sets your balance back to \(MoneyFormat.usd(Wallet.starting.usd)) and 0 BTC. This can't be undone.")
            }
        }
    }
}

#Preview {
    let container = AppContainer.preview()
    SettingsView(viewModel: SettingsViewModel(portfolio: container.portfolioStore, isStorageUnavailable: false))
}
