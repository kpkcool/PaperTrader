//
//  SettingsView.swift
//  PaperTrader
//

import Domain
import SwiftUI

struct SettingsView: View {
    let viewModel: SettingsViewModel
    @State private var isConfirmingReset = false
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = AppAppearance.defaultValue

    var body: some View {
        NavigationStack {
            Form {
                if viewModel.isStorageUnavailable {
                    Section {
                        Label(L10n.Settings.storageUnavailable,
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                Section(L10n.Settings.appearance) {
                    Picker(L10n.Settings.appearance, selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section {
                    Button(role: .destructive) {
                        isConfirmingReset = true
                    } label: {
                        HStack {
                            Label(L10n.Settings.resetAccount, systemImage: "arrow.counterclockwise")
                                .foregroundStyle(.red)
                            if viewModel.isResetting {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(viewModel.isResetting || viewModel.portfolio.portfolio == nil)
                } header: {
                    Text(L10n.Settings.account)
                } footer: {
                    Text(L10n.Settings.resetFooter(MoneyFormat.usd(Wallet.starting.usd)))
                }

                Section {
                    LabeledContent(L10n.Settings.market, value: L10n.Settings.marketValue)
                    LabeledContent(L10n.Settings.provider, value: L10n.Settings.providerValue)
                    LabeledContent(L10n.Settings.candles, value: L10n.Settings.candlesValue)
                    LabeledContent(L10n.Settings.hosts) {
                        VStack(alignment: .trailing) {
                            ForEach(viewModel.marketHosts, id: \.self) { Text($0) }
                        }
                        .font(.footnote)
                    }
                } header: {
                    Text(L10n.Settings.dataSource)
                } footer: {
                    Text(L10n.Settings.dataSourceFooter)
                }

                Section(L10n.Settings.about) {
                    LabeledContent(L10n.Settings.version, value: viewModel.appVersion)
                }
            }
            .navigationTitle(L10n.Tab.settings)
            .toast(viewModel.toast) { viewModel.toast = nil }
            // A centred system alert with Cancel / Reset (iOS 26 shows a confirmation dialog as a popover
            // anchored to the button, which reads less clearly for a destructive action).
            .alert(L10n.Settings.resetAlertTitle, isPresented: $isConfirmingReset) {
                Button(L10n.Common.cancel, role: .cancel) {}
                Button(L10n.Settings.reset, role: .destructive) {
                    Task { await viewModel.resetAccount() }
                }
            } message: {
                Text(L10n.Settings.resetAlertMessage(MoneyFormat.usd(Wallet.starting.usd)))
            }
        }
    }
}

#Preview {
    let container = AppContainer.preview()
    SettingsView(viewModel: SettingsViewModel(portfolio: container.portfolioStore, isStorageUnavailable: false))
}
