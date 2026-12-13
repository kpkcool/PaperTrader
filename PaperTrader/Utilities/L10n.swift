//
//  L10n.swift
//  PaperTrader
//

import Foundation

/// Every user-facing string in the app, grouped by screen.
///
/// The text lives in `Localizable.xcstrings` under semantic keys (for example `trade.order.buyBitcoin`).
/// This file maps each key to a typed name, so call sites read `L10n.Trade.buyBitcoin` and a misspelt
/// name is a compile error instead of a raw key on screen. Strings that take values are functions;
/// their catalog text uses format specifiers (`%@`, `%lld`, positional `%1$@` when there are several)
/// so a translation can put the values in its own order.
///
/// Properties are computed, not stored, so they always resolve in the current language.
/// `nonisolated`: a lookup is safe from any thread (the app target defaults to the main actor).
nonisolated enum L10n {
    /// Tab bar items, also used as screen titles.
    nonisolated enum Tab {
        static var trade: String { String(localized: "tab.trade", comment: "Tab bar item and Trade screen title") }
        static var portfolio: String { String(localized: "tab.portfolio", comment: "Tab bar item and Portfolio screen title") }
        static var history: String { String(localized: "tab.history", comment: "Tab bar item and History screen title") }
        static var settings: String { String(localized: "tab.settings", comment: "Tab bar item and Settings screen title") }
    }

    /// Words used on more than one screen.
    nonisolated enum Common {
        static var retry: String { String(localized: "common.retry", comment: "Button: try loading market data again") }
        static var tryAgain: String { String(localized: "common.tryAgain", comment: "Button: try loading saved data again") }
        static var cancel: String { String(localized: "common.cancel", comment: "Alert button") }
        static var done: String { String(localized: "common.done", comment: "Button above the keyboard that closes it") }
        static var buy: String { String(localized: "common.side.buy", comment: "Trade side") }
        static var sell: String { String(localized: "common.side.sell", comment: "Trade side") }
        static var bitcoin: String { String(localized: "common.asset.bitcoin", comment: "Asset name") }
        static var usDollars: String { String(localized: "common.asset.usDollars", comment: "Asset name") }
        static func approximately(_ amount: String) -> String {
            String(format: String(localized: "common.approximately", comment: "Approximate converted amount, e.g. ≈ $12.40"), amount)
        }
    }

    /// The connection status shown next to the price.
    nonisolated enum Connection {
        static var connecting: String { String(localized: "connection.status.connecting", comment: "Connection status") }
        static var live: String { String(localized: "connection.status.live", comment: "Connection status: receiving live prices") }
        static var reconnecting: String { String(localized: "connection.status.reconnecting", comment: "Connection status") }
        static var offline: String { String(localized: "connection.status.offline", comment: "Connection status: no internet") }
        static var unavailableInRegion: String { String(localized: "connection.status.unavailableInRegion", comment: "Connection status") }
        static var unavailable: String { String(localized: "connection.status.unavailable", comment: "Connection status") }
    }

    /// The connection banner at the top of Trade and Portfolio.
    nonisolated enum Banner {
        static var offlineTitle: String { String(localized: "banner.offline.title", comment: "Banner title") }
        static var offlineMessage: String { String(localized: "banner.offline.message", comment: "Banner message") }
        static var reconnectingTitle: String { String(localized: "banner.reconnecting.title", comment: "Banner title") }
        static var reconnectingMessage: String { String(localized: "banner.reconnecting.message", comment: "Banner message") }
        static var delayedTitle: String { String(localized: "banner.delayed.title", comment: "Banner title") }
        static var delayedMessage: String { String(localized: "banner.delayed.message", comment: "Banner message; Retry is the button next to it") }
        static var unavailableTitle: String { String(localized: "banner.unavailable.title", comment: "Banner title") }
        static var regionBlockedMessage: String { String(localized: "banner.unavailable.regionBlockedMessage", comment: "Banner message") }
        static var unavailableMessage: String { String(localized: "banner.unavailable.message", comment: "Banner message") }
    }

    /// The Trade screen.
    nonisolated enum Trade {
        static var pair: String { String(localized: "trade.header.pair", comment: "Market pair under the coin name") }
        static var oneHour: String { String(localized: "trade.header.oneHour", comment: "Period of the price change: one hour") }
        static func lastKnownPrice(_ time: String) -> String {
            String(format: String(localized: "trade.header.lastKnownPrice", comment: "Shown while offline; the argument is a time"), time)
        }
        static func priceNotAvailableAccessibility(_ status: String) -> String {
            String(format: String(localized: "trade.header.accessibility.notAvailable", comment: "VoiceOver; the argument is the connection status"), status)
        }
        static func lastKnownPriceAccessibility(_ price: String, _ status: String) -> String {
            String(format: String(localized: "trade.header.accessibility.lastKnown", comment: "VoiceOver; price, then connection status"), price, status)
        }
        static func priceRisingAccessibility(_ price: String) -> String {
            String(format: String(localized: "trade.header.accessibility.rising", comment: "VoiceOver"), price)
        }
        static func priceFallingAccessibility(_ price: String) -> String {
            String(format: String(localized: "trade.header.accessibility.falling", comment: "VoiceOver"), price)
        }
        static func priceAccessibility(_ price: String) -> String {
            String(format: String(localized: "trade.header.accessibility.unchanged", comment: "VoiceOver"), price)
        }
        static func hourChangeAccessibility(_ change: String) -> String {
            String(format: String(localized: "trade.header.accessibility.hourChange", comment: "VoiceOver; the argument is a percentage"), change)
        }
        static func chartUpdated(_ time: String) -> String {
            String(format: String(localized: "trade.chart.updated", comment: "Chart freshness badge; the argument is a time"), time)
        }
        static var chartUpdating: String { String(localized: "trade.chart.updating", comment: "Chart freshness badge") }
        static var chartLoading: String { String(localized: "trade.chart.loading") }
        static var chartOfflineTitle: String { String(localized: "trade.chart.offline.title", comment: "Chart empty state") }
        static var chartOfflineMessage: String { String(localized: "trade.chart.offline.message", comment: "Chart empty state") }
        static var chartUnavailableTitle: String { String(localized: "trade.chart.unavailable.title", comment: "Chart empty state") }
        static var chartRegionBlockedMessage: String { String(localized: "trade.chart.unavailable.regionBlockedMessage", comment: "Chart empty state") }
        static var chartLoadFailedMessage: String { String(localized: "trade.chart.unavailable.loadFailedMessage", comment: "Chart empty state") }
        static var amount: String { String(localized: "trade.order.amount", comment: "Label above the amount field") }
        static var amountPlaceholder: String { String(localized: "trade.order.amountPlaceholder", comment: "Amount field placeholder") }
        static var amountInUSDAccessibility: String { String(localized: "trade.order.accessibility.amountInUSD", comment: "VoiceOver") }
        static var amountInBitcoinAccessibility: String { String(localized: "trade.order.accessibility.amountInBitcoin", comment: "VoiceOver") }
        static var switchUnitHint: String { String(localized: "trade.order.accessibility.switchUnitHint", comment: "VoiceOver hint for the USD/BTC button") }
        static var max: String { String(localized: "trade.order.max", comment: "Quick amount chip: the whole balance") }
        static func available(_ amount: String) -> String {
            String(format: String(localized: "trade.order.available", comment: "Balance under the amount field"), amount)
        }
        static var buyBitcoin: String { String(localized: "trade.order.buyBitcoin", comment: "Main button") }
        static var sellBitcoin: String { String(localized: "trade.order.sellBitcoin", comment: "Main button") }
        static func atPrice(_ price: String) -> String {
            String(format: String(localized: "trade.order.atPrice", comment: "Under the main button; the argument is a price"), price)
        }
        static var enterAmountHint: String { String(localized: "trade.order.accessibility.enterAmountHint", comment: "VoiceOver hint for the disabled button") }
        static var waitingForLivePrice: String { String(localized: "trade.order.waiting.livePrice", comment: "Shown on the disabled button") }
        static var portfolioUnavailable: String { String(localized: "trade.order.waiting.portfolioUnavailable", comment: "Shown on the disabled button") }
        static var loadingPortfolio: String { String(localized: "trade.order.waiting.loadingPortfolio", comment: "Shown on the disabled button") }
        static var noLivePriceError: String { String(localized: "trade.order.error.noLivePrice", comment: "Error under the form") }
        static func boughtToast(_ bitcoin: String, _ price: String) -> String {
            String(format: String(localized: "trade.toast.bought", comment: "Order filled: bitcoin amount, then price"), bitcoin, price)
        }
        static func soldToast(_ bitcoin: String, _ price: String) -> String {
            String(format: String(localized: "trade.toast.sold", comment: "Order filled: bitcoin amount, then price"), bitcoin, price)
        }
    }

    /// The Portfolio screen.
    nonisolated enum Portfolio {
        static var loading: String { String(localized: "portfolio.loading") }
        static var loadFailed: String { String(localized: "portfolio.loadFailed", comment: "Empty state title") }
        static var totalValue: String { String(localized: "portfolio.totalValue") }
        static func profitAndLoss(_ amount: String, _ percent: String) -> String {
            String(format: String(localized: "portfolio.profitAndLoss", comment: "Change since start: amount, then percentage"), amount, percent)
        }
        static var sinceStart: String { String(localized: "portfolio.sinceStart", comment: "After the profit and loss") }
        static func atLivePrice(_ price: String) -> String {
            String(format: String(localized: "portfolio.valuation.live"), price)
        }
        static func offlineLastKnownPrice(_ price: String, _ date: String) -> String {
            String(format: String(localized: "portfolio.valuation.offline", comment: "Price, then date and time"), price, date)
        }
        static var waitingForPrice: String { String(localized: "portfolio.valuation.waiting") }
        static var assets: String { String(localized: "portfolio.assets", comment: "Section title above the list of assets") }
        static var availableToTrade: String { String(localized: "portfolio.asset.availableToTrade", comment: "Under US dollars in the assets list") }
    }

    /// The History screen.
    nonisolated enum History {
        static var loading: String { String(localized: "history.loading") }
        static var loadFailed: String { String(localized: "history.loadFailed", comment: "Empty state title") }
        static var emptyTitle: String { String(localized: "history.empty.title", comment: "Empty state title") }
        static var emptyMessage: String { String(localized: "history.empty.message", comment: "Empty state message") }
        static var startTrading: String { String(localized: "history.empty.startTrading", comment: "Button: opens the Trade tab") }
        static var today: String { String(localized: "history.section.today", comment: "Section header") }
        static var yesterday: String { String(localized: "history.section.yesterday", comment: "Section header") }
        static var boughtBitcoin: String { String(localized: "history.row.bought", comment: "Trade row title") }
        static var soldBitcoin: String { String(localized: "history.row.sold", comment: "Trade row title") }
        static func timeAndPrice(_ time: String, _ price: String) -> String {
            String(format: String(localized: "history.row.timeAndPrice", comment: "Trade time, then price per bitcoin"), time, price)
        }
        static func boughtAccessibility(_ bitcoin: String, _ total: String, _ price: String, _ date: String) -> String {
            String(format: String(localized: "history.row.accessibility.bought", comment: "VoiceOver: bitcoin amount, total, price, date"), bitcoin, total, price, date)
        }
        static func soldAccessibility(_ bitcoin: String, _ total: String, _ price: String, _ date: String) -> String {
            String(format: String(localized: "history.row.accessibility.sold", comment: "VoiceOver: bitcoin amount, total, price, date"), bitcoin, total, price, date)
        }
    }

    /// The Settings screen.
    nonisolated enum Settings {
        static var storageUnavailable: String { String(localized: "settings.storageUnavailable", comment: "Warning") }
        static var appearance: String { String(localized: "settings.appearance", comment: "Section title") }
        static var account: String { String(localized: "settings.account", comment: "Section title") }
        static var resetAccount: String { String(localized: "settings.account.reset", comment: "Button") }
        static func resetFooter(_ balance: String) -> String {
            String(format: String(localized: "settings.account.resetFooter", comment: "The argument is the starting balance"), balance)
        }
        static var resetAlertTitle: String { String(localized: "settings.account.resetAlert.title", comment: "Alert title") }
        static func resetAlertMessage(_ balance: String) -> String {
            String(format: String(localized: "settings.account.resetAlert.message", comment: "The argument is the starting balance"), balance)
        }
        static var reset: String { String(localized: "settings.account.resetAlert.confirm", comment: "Alert button") }
        static var resetFailed: String { String(localized: "settings.account.resetFailed", comment: "Toast when the reset could not be saved") }
        static func resetDone(_ balance: String) -> String {
            String(format: String(localized: "settings.account.resetDone", comment: "Toast; the argument is the starting balance"), balance)
        }
        static var dataSource: String { String(localized: "settings.dataSource", comment: "Section title") }
        static var market: String { String(localized: "settings.dataSource.market") }
        static var marketValue: String { String(localized: "settings.dataSource.marketValue") }
        static var provider: String { String(localized: "settings.dataSource.provider") }
        static var providerValue: String { String(localized: "settings.dataSource.providerValue") }
        static var candles: String { String(localized: "settings.dataSource.candles") }
        static var candlesValue: String { String(localized: "settings.dataSource.candlesValue", comment: "Candle interval") }
        static var hosts: String { String(localized: "settings.dataSource.hosts", comment: "Server host names") }
        static var dataSourceFooter: String { String(localized: "settings.dataSource.footer") }
        static var about: String { String(localized: "settings.about", comment: "Section title") }
        static var version: String { String(localized: "settings.about.version") }
    }

    /// Options of the appearance picker in Settings.
    nonisolated enum Appearance {
        static var system: String { String(localized: "appearance.system", comment: "Appearance option: follow the device setting") }
        static var light: String { String(localized: "appearance.light", comment: "Appearance option: light mode") }
        static var dark: String { String(localized: "appearance.dark", comment: "Appearance option: dark mode") }
    }

    /// The candlestick chart and its VoiceOver description.
    nonisolated enum Chart {
        static var time: String { String(localized: "chart.axis.time", comment: "Chart value name") }
        static var open: String { String(localized: "chart.axis.open", comment: "Candle opening price") }
        static var high: String { String(localized: "chart.axis.high", comment: "Candle highest price") }
        static var low: String { String(localized: "chart.axis.low", comment: "Candle lowest price") }
        static var close: String { String(localized: "chart.axis.close", comment: "Candle closing price") }
        static var livePrice: String { String(localized: "chart.axis.livePrice", comment: "Chart value name") }
        static func accessibilityLabel(_ minutes: Int) -> String {
            String(format: String(localized: "chart.accessibility.label", comment: "VoiceOver"), minutes)
        }
        static var noData: String { String(localized: "chart.accessibility.noData", comment: "VoiceOver") }
        static func summary(_ first: String, _ last: String, _ low: String, _ high: String) -> String {
            String(format: String(localized: "chart.accessibility.summary", comment: "VoiceOver: first price, last price, lowest, highest"), first, last, low, high)
        }
    }

    /// Order errors, shown under the order form.
    nonisolated enum Error {
        static var invalidNumber: String { String(localized: "error.order.invalidNumber") }
        static var amountNotPositive: String { String(localized: "error.order.amountNotPositive") }
        static var usdDecimalPlaces: String { String(localized: "error.order.usdDecimalPlaces") }
        static func btcDecimalPlaces(_ places: Int) -> String {
            String(format: String(localized: "error.order.btcDecimalPlaces"), places)
        }
        static func minimumOrder(_ amount: String) -> String {
            String(format: String(localized: "error.order.minimumOrder"), amount)
        }
        static func notEnoughUSD(_ available: String) -> String {
            String(format: String(localized: "error.order.notEnoughUSD"), available)
        }
        static func notEnoughBTC(_ available: String) -> String {
            String(format: String(localized: "error.order.notEnoughBTC"), available)
        }
        static var amountTooLarge: String { String(localized: "error.order.amountTooLarge") }
        static var stalePrice: String { String(localized: "error.order.stalePrice") }
        static var orderInProgress: String { String(localized: "error.order.inProgress") }
        static var portfolioLoading: String { String(localized: "error.order.portfolioLoading") }
        static var saveFailed: String { String(localized: "error.order.saveFailed") }
    }
}
