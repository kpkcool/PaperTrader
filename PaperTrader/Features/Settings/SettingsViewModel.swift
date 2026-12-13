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
                message: L10n.Settings.resetDone(MoneyFormat.usd(Wallet.starting.usd)),
                style: .success
            )
        } catch {
            // `saveFailed` reads as a trade error ("The trade couldn't be saved"), so a reset says so in its own words.
            let message = error == .saveFailed ? L10n.Settings.resetFailed : error.message
            toast = Toast(message: message, style: .failure)
        }
    }
}
