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
                .navigationTitle("Portfolio")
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
                    valueCard
                    allocationCard(wallet)
                    balancesCard(wallet)
                }
                .padding()
                // On iPad, keep the cards a readable width instead of stretching edge to edge.
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
        } else if viewModel.portfolio.loadFailed {
            ContentUnavailableView {
                Label("Couldn't load your portfolio", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("Try again") { Task { await viewModel.portfolio.load() } }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ProgressView("Loading portfolio…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Total value

    private var valueCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Total value")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.8))

            Text(viewModel.totalValue.map(MoneyFormat.usd) ?? "—")
                .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())  // scales with Dynamic Type
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .animation(.snappy, value: viewModel.totalValue)
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            if let pnl = viewModel.profitAndLoss {
                HStack(spacing: 4) {
                    Image(systemName: pnl.rawValue >= 0 ? "arrow.up.right" : "arrow.down.right")
                    Text("\(MoneyFormat.signedUSD(pnl)) · \(MoneyFormat.signedPercent(pnl, of: Wallet.starting.usd))")
                    Text("since start")
                        .opacity(0.8)
                }
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.white.opacity(0.18), in: Capsule())
            }

            valuationNote
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var valuationNote: some View {
        if let tick = viewModel.valuationTick {
            if viewModel.isLivePrice {
                Text("At the live price \(MoneyFormat.usd(tick.price))")
            } else {
                Text("Offline · last known price \(MoneyFormat.usd(tick.price)), \(tick.receivedAt.formatted(date: .abbreviated, time: .shortened))")
            }
        } else {
            Text("Waiting for the live price to value your bitcoin")
        }
    }

    // MARK: - Allocation

    @ViewBuilder
    private func allocationCard(_ wallet: Wallet) -> some View {
        if let share = viewModel.bitcoinShare {
            VStack(alignment: .leading, spacing: 10) {
                Text("Allocation")
                    .font(.headline)

                GeometryReader { proxy in
                    HStack(spacing: 3) {
                        Capsule().fill(Color.green.gradient)
                            .frame(width: max(proxy.size.width * (1 - share) - 1.5, 0))
                        Capsule().fill(Color.orange.gradient)
                    }
                }
                .frame(height: 10)
                .accessibilityHidden(true)

                HStack {
                    legend("US dollars", share: 1 - share, color: .green)
                    Spacer()
                    legend("Bitcoin", share: share, color: .orange)
                }
            }
            .card()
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
                symbol: "dollarsign", gradient: [.green, .mint],
                title: "US dollars", amount: MoneyFormat.usd(wallet.usd), detail: nil
            )
            Divider()
            BalanceRow(
                symbol: "bitcoinsign", gradient: [.orange, .yellow],
                title: "Bitcoin", amount: MoneyFormat.btc(wallet.btc),
                detail: viewModel.bitcoinValue.map { "≈ " + MoneyFormat.usd($0) }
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
