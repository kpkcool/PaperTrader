//
//  PortfolioView.swift
//  PaperTrader
//

import Domain
import SwiftUI

/// Balances, live total value, allocation and profit/loss against the $10,000 start.
struct PortfolioView: View {
    let viewModel: PortfolioViewModel

    var body: some View {
        NavigationStack {
            content
                .background(Color(.systemGroupedBackground))
                .navigationTitle(L10n.Tab.portfolio)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let wallet = viewModel.wallet {
            ScrollView {
                VStack(spacing: 16) {
                    if let notice = viewModel.market.notice {
                        ConnectionBanner(notice: notice) {
                            Task { await viewModel.market.retry() }
                        }
                    }
                    summaryCard
                    balancesCard(wallet)
                }
                .padding()
                // On iPad, keep the cards a readable width instead of stretching edge to edge.
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
        } else if viewModel.portfolio.loadFailed {
            ContentUnavailableView {
                Label(L10n.Portfolio.loadFailed, systemImage: "exclamationmark.triangle")
            } actions: {
                Button(L10n.Common.tryAgain) { Task { await viewModel.portfolio.load() } }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ProgressView(L10n.Portfolio.loading)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Summary

    /// Total value as the hero number, gain/loss since the start, how it is valued, and the allocation.
    /// Plain system surfaces (no artwork), so it reads cleanly in light and dark mode.
    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.Portfolio.totalValue)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Text(viewModel.totalValue.map(MoneyFormat.usd) ?? "—")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())  // scales with Dynamic Type
                    .contentTransition(.numericText())
                    .animation(.snappy, value: viewModel.totalValue)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                if let pnl = viewModel.profitAndLoss {
                    profitAndLoss(pnl)
                }

                valuationNote
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            if let share = viewModel.bitcoinShare {
                Divider()
                allocation(bitcoinShare: share)
            }
        }
        .card()
    }

    /// "↗ +$2.42 · +0.02%  since start", green for a gain and red for a loss.
    private func profitAndLoss(_ pnl: USDCents) -> some View {
        let isGain = pnl.rawValue >= 0
        let color: Color = isGain ? .tradeGreen : .tradeRed
        return HStack(spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: isGain ? "arrow.up.right" : "arrow.down.right")
                Text(L10n.Portfolio.profitAndLoss(MoneyFormat.signedUSD(pnl),
                                                  MoneyFormat.signedPercent(pnl, of: Wallet.starting.usd)))
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())

            Text(L10n.Portfolio.sinceStart)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var valuationNote: some View {
        if let tick = viewModel.valuationTick {
            if viewModel.isLivePrice {
                Text(L10n.Portfolio.atLivePrice(MoneyFormat.usd(tick.price)))
            } else {
                Text(L10n.Portfolio.offlineLastKnownPrice(MoneyFormat.usd(tick.price), tick.receivedAt.formatted(date: .abbreviated, time: .shortened)))
            }
        } else {
            Text(L10n.Portfolio.waitingForPrice)
        }
    }

    // MARK: - Allocation

    /// Teal for dollars and orange for bitcoin: green is kept for "gain" so the two never get confused.
    private static let dollarColor = Color.teal
    private static let bitcoinColor = Color.orange

    private func allocation(bitcoinShare share: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.Portfolio.allocation)
                .font(.subheadline.weight(.semibold))

            GeometryReader { proxy in
                HStack(spacing: 3) {
                    if share < 1 {
                        Capsule().fill(Self.dollarColor.gradient)
                            .frame(width: max(proxy.size.width * (1 - share) - 1.5, 0))
                    }
                    if share > 0 {
                        Capsule().fill(Self.bitcoinColor.gradient)
                    }
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            HStack {
                legend(L10n.Common.usDollars, share: 1 - share, color: Self.dollarColor)
                Spacer()
                legend(L10n.Common.bitcoin, share: share, color: Self.bitcoinColor)
            }
        }
    }

    private func legend(_ title: String, share: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
            Text(share.formatted(.percent.precision(.fractionLength(1))))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Balances

    private func balancesCard(_ wallet: Wallet) -> some View {
        VStack(spacing: 14) {
            BalanceRow(
                symbol: "dollarsign", gradient: [Self.dollarColor, .mint],
                title: L10n.Common.usDollars, amount: MoneyFormat.usd(wallet.usd), detail: nil
            )
            Divider()
            BalanceRow(
                symbol: "bitcoinsign", gradient: [Self.bitcoinColor, .yellow],
                title: L10n.Common.bitcoin, amount: MoneyFormat.btc(wallet.btc),
                detail: viewModel.bitcoinValue.map { L10n.Common.approximately(MoneyFormat.usd($0)) }
            )
        }
        .card()
    }
}

private struct BalanceRow: View {
    let symbol: String
    let gradient: [Color]
    let title: String
    let amount: String
    let detail: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(LinearGradient(colors: gradient, startPoint: .bottomLeading, endPoint: .topTrailing), in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.body.weight(.medium))
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(amount)
                    .font(.body.weight(.semibold))
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Light") {
    let container = AppContainer.preview()
    PortfolioView(viewModel: PortfolioViewModel(market: container.marketStore, portfolio: container.portfolioStore))
        .task { await container.portfolioStore.load() }
}

#Preview("Dark") {
    let container = AppContainer.preview()
    PortfolioView(viewModel: PortfolioViewModel(market: container.marketStore, portfolio: container.portfolioStore))
        .task { await container.portfolioStore.load() }
        .preferredColorScheme(.dark)
}
