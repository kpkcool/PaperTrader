//
//  SettingsViewModel.swift
//  PaperTrader
//

import DataLayer
import Domain
import Foundation
import Observation
import UseCases

@Observable
final class SettingsViewModel {
    let portfolio: PortfolioStore
    /// True if the database could not be opened and the app is running without saving.
    let isStorageUnavailable: Bool

    private(set) var isResetting = false
    /// Result of the last reset, shown as a toast.
    var toast: Toast?

    /// Hosts shown under "Data source", in the order they are tried.
    let marketHosts: [String] = BinanceConfig.default.endpoints.map(\.restHost)

    var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }

    init(portfolio: PortfolioStore, isStorageUnavailable: Bool) {
        self.portfolio = portfolio
        self.isStorageUnavailable = isStorageUnavailable
    }

    func resetAccount() async {
        isResetting = true
        defer { isResetting = false }
        do throws(OrderError) {
            try await portfolio.resetAccount()
            toast = Toast(
                message: "Account reset · \(MoneyFormat.usd(Wallet.starting.usd)) and 0 BTC",
                style: .success
            )
        } catch {
            toast = Toast(message: error.message, style: .failure)
        }
    }
}
