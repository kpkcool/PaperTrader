//
//  HistoryView.swift
//  PaperTrader
//

import Domain
import SwiftUI

/// The trade ledger, newest first.
struct HistoryView: View {
    let viewModel: HistoryViewModel
    /// Switches to the Trade tab from the empty state.
    var onStartTrading: () -> Void = {}

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(L10n.Tab.history)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView(L10n.History.loading)
        case .failed:
            ContentUnavailableView {
                Label(L10n.History.loadFailed, systemImage: "exclamationmark.triangle")
            } actions: {
                Button(L10n.Common.tryAgain) { Task { await viewModel.retry() } }
                    .buttonStyle(.borderedProminent)
            }
        case .empty:
            ContentUnavailableView {
                Label(L10n.History.emptyTitle, systemImage: "list.bullet.rectangle")
            } description: {
                Text(L10n.History.emptyMessage)
            } actions: {
                Button(L10n.History.startTrading, action: onStartTrading)
                    .buttonStyle(.borderedProminent)
            }
        case .trades(let trades):
            List {
                ForEach(HistoryViewModel.sections(for: trades)) { section in
                    Section {
                        ForEach(section.trades) { trade in
                            TradeRow(trade: trade)
                        }
                    } header: {
                        Text(Self.title(for: section.day))
                    }
                }
            }
        }
    }

    /// "Today", "Yesterday", or "Mon, Dec 8".
    private static func title(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return L10n.History.today }
        if calendar.isDateInYesterday(day) { return L10n.History.yesterday }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

private struct TradeRow: View {
    let trade: Trade

    private var isBuy: Bool { trade.side == .buy }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isBuy ? "arrow.down" : "arrow.up")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isBuy ? .tradeGreen : .tradeRed)
                .frame(width: 36, height: 36)
                .background((isBuy ? Color.tradeGreen : Color.tradeRed).opacity(0.15), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(isBuy ? L10n.History.boughtBitcoin : L10n.History.soldBitcoin)
                    .font(.body.weight(.semibold))
                // Time only (the day is in the section header), then the execution price.
                Text(L10n.History.timeAndPrice(trade.executedAt.formatted(date: .omitted, time: .shortened),
                                               MoneyFormat.usd(trade.price)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text((isBuy ? "+" : "−") + MoneyFormat.btc(trade.btcAmount))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isBuy ? .tradeGreen : .tradeRed)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                // What the wallet paid or received in dollars: "−$2,500.00" for a buy, "+$2,500.00" for a sell.
                Text(MoneyFormat.signedUSD(isBuy ? USDCents(-trade.usdAmount.rawValue) : trade.usdAmount))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .monospacedDigit()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// Whole sentences (not "Bought"/"Sold" + fragments), so each can be translated with its own word order.
    private var accessibilityText: String {
        let btc = MoneyFormat.btc(trade.btcAmount)
        let total = MoneyFormat.usd(trade.usdAmount)
        let price = MoneyFormat.usd(trade.price)
        let time = trade.executedAt.formatted(date: .abbreviated, time: .shortened)
        return isBuy
            ? L10n.History.boughtAccessibility(btc, total, price, time)
            : L10n.History.soldAccessibility(btc, total, price, time)
    }
}

#Preview {
    let container = AppContainer.preview()
    HistoryView(viewModel: HistoryViewModel(portfolio: container.portfolioStore))
        .task { await container.portfolioStore.load() }
}
