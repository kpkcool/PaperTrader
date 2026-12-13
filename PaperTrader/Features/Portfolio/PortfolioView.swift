//
//  PortfolioView.swift
//  PaperTrader
//

import Domain
import SwiftUI

/// The wallet home: total balance and gain/loss against the $10,000 start, quick actions,
/// and the assets held with their live value.
struct PortfolioView: View {
    let viewModel: PortfolioViewModel
    /// Opens the Trade tab with this side selected.
    var onTrade: (TradeSide) -> Void = { _ in }
    /// Opens the History tab.
    var onShowHistory: () -> Void = {}

    /// The balance is the hero of the screen: larger than a large title, and still scaled by Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize: CGFloat = 42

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
                VStack(spacing: 28) {
                    if let notice = viewModel.market.notice {
                        ConnectionBanner(notice: notice) {
                            Task { await viewModel.market.retry() }
                        }
                    }
                    walletCard
                    assetsSection(wallet)
                }
                .padding()
                // On iPad, keep the content a readable width instead of stretching edge to edge.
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

    // MARK: - Wallet card

    /// Balance and quick actions on one card: the card surface with a faint accent glow from the top
    /// and a fine accent border. Minimal, and the same look on light and dark backgrounds.
    private var walletCard: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(spacing: 24) {
            balanceHeader
            quickActions
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background {
            shape
                .fill(Color(.secondarySystemGroupedBackground))
                .overlay {
                    shape.fill(
                        LinearGradient(colors: [Color.accentColor.opacity(0.16), .clear],
                                       startPoint: .top, endPoint: .center)
                    )
                }
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(colors: [Color.accentColor.opacity(0.55), Color.accentColor.opacity(0.08)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1
            )
        }
    }

    // MARK: - Balance

    /// Centred on the page, without a card, like a wallet's home screen.
    private var balanceHeader: some View {
        VStack(spacing: 8) {
            Text(L10n.Portfolio.totalValue)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            Text(viewModel.totalValue.map(MoneyFormat.usd) ?? "—")
                .font(.system(size: balanceSize, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
                .animation(.snappy, value: viewModel.totalValue)
                .minimumScaleFactor(0.5)
                .lineLimit(1)

            if let pnl = viewModel.profitAndLoss {
                profitAndLoss(pnl)
            }

            valuationNote
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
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

    // MARK: - Quick actions

    private var quickActions: some View {
        HStack(spacing: 36) {
            // Green and red, as Buy and Sell are everywhere else in the app; History is not a trade, so brand violet.
            QuickActionButton(title: L10n.Common.buy, systemImage: "arrow.down", tint: .tradeGreen) { onTrade(.buy) }
            QuickActionButton(title: L10n.Common.sell, systemImage: "arrow.up", tint: .tradeRed) { onTrade(.sell) }
            QuickActionButton(title: L10n.Tab.history, systemImage: "clock.arrow.circlepath", tint: .accentColor,
                              action: onShowHistory)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Assets

    private func assetsSection(_ wallet: Wallet) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.Portfolio.assets)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 4)

            VStack(spacing: 16) {
                if let share = viewModel.bitcoinShare {
                    allocation(bitcoinShare: share)
                    Divider()
                }
                AssetRow(
                    asset: .bitcoin,
                    title: L10n.Common.bitcoin,
                    subtitle: bitcoinPriceText,
                    value: viewModel.bitcoinValue.map(MoneyFormat.usd) ?? "—",
                    amount: MoneyFormat.btc(wallet.btc)
                )
                Divider()
                AssetRow(
                    asset: .usDollar,
                    title: L10n.Common.usDollars,
                    subtitle: Text(L10n.Portfolio.availableToTrade).foregroundStyle(.secondary),
                    value: MoneyFormat.usd(wallet.usd),
                    amount: nil
                )
            }
            .card()
        }
    }

    /// Bitcoin's live price, green or red with the last tick; grey when it is only the last known price.
    private var bitcoinPriceText: Text {
        guard let tick = viewModel.valuationTick else { return Text(verbatim: "—").foregroundStyle(.secondary) }
        let price = Text(MoneyFormat.usd(tick.price))
        guard viewModel.isLivePrice else { return price.foregroundStyle(.secondary) }
        return switch viewModel.market.priceDirection {
        case .up: price.foregroundStyle(Color.tradeGreen)
        case .down: price.foregroundStyle(Color.tradeRed)
        case .unchanged: price.foregroundStyle(.secondary)
        }
    }

    private static let dollarColor = Color.teal
    private static let bitcoinColor = Color.orange

    private func allocation(bitcoinShare share: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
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
}

/// A round coloured button with a label under it, as on a wallet's home screen.
private struct QuickActionButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 50

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: diameter, height: diameter)
                    .background(tint.gradient, in: Circle())
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Icon, name and subtitle on the left; value and amount held on the right.
private struct AssetRow: View {
    let asset: AssetIcon.Asset
    let title: String
    let subtitle: Text
    let value: String
    let amount: String?

    var body: some View {
        HStack(spacing: 12) {
            AssetIcon(asset: asset)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                subtitle
                    .font(.subheadline)
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    .font(.body.weight(.semibold))
                if let amount {
                    Text(amount)
                        .font(.subheadline)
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
