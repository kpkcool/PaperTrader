//
//  HistoryViewModel.swift
//  PaperTrader
//

import Domain
import Foundation
import Observation

/// Maps the portfolio's ledger to what the History screen shows.
@Observable
final class HistoryViewModel {
    enum State {
        case loading
        case failed
        case empty
        case trades([Trade])
    }

    let portfolio: PortfolioStore

    init(portfolio: PortfolioStore) {
        self.portfolio = portfolio
    }

    var state: State {
        guard let snapshot = portfolio.portfolio else {
            return portfolio.loadFailed ? .failed : .loading
        }
        // The store keeps trades newest first, which is the order the ledger shows.
        return snapshot.trades.isEmpty ? .empty : .trades(snapshot.trades)
    }

    /// Trades grouped by calendar day, newest day first; trades inside a day stay newest first.
    struct DaySection: Identifiable {
        let day: Date
        let trades: [Trade]
        var id: Date { day }
    }

    static func sections(for trades: [Trade], calendar: Calendar = .current) -> [DaySection] {
        var sections: [DaySection] = []
        for trade in trades {
            let day = calendar.startOfDay(for: trade.executedAt)
            if let last = sections.last, last.day == day {
                sections[sections.count - 1] = DaySection(day: day, trades: last.trades + [trade])
            } else {
                sections.append(DaySection(day: day, trades: [trade]))
            }
        }
        return sections
    }

    func retry() async {
        await portfolio.load()
    }
}
