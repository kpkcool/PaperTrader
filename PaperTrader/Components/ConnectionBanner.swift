//
//  ConnectionBanner.swift
//  PaperTrader
//

import Domain
import Foundation
import SwiftUI

/// What the connection banner should say, if anything. Decided from the connection state *and* how
/// long prices have not been live, so brief hiccups don't flash a banner, and a long outage settles
/// into a calm message instead of an endless spinner.
enum ConnectionNotice: Equatable {
    case offline
    case reconnecting
    /// Reconnecting has been failing for a while; retries continue in the background.
    case delayed
    case unavailable(regionBlocked: Bool)

    /// Reconnects shorter than this show no banner (the status pill already shows a spinner).
    static let gracePeriod: TimeInterval = 5
    /// After this long without live prices, stop spinning and show the calm "delayed" message.
    static let delayedAfter: TimeInterval = 30

    init?(connection: ConnectionStatus, notLiveSince: Date?, now: Date) {
        switch connection {
        case .live, .idle:
            return nil
        case .offline:
            self = .offline
        case .unavailable(.regionBlocked):
            self = .unavailable(regionBlocked: true)
        case .unavailable:
            self = .unavailable(regionBlocked: false)
        case .connecting, .reconnecting:
            let waited = notLiveSince.map { now.timeIntervalSince($0) } ?? 0
            if waited < Self.gracePeriod { return nil }
            self = waited < Self.delayedAfter ? .reconnecting : .delayed
        }
    }
}

/// Explains why prices are not live, and offers to retry now.
struct ConnectionBanner: View {
    let notice: ConnectionNotice
    let onRetry: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if notice == .reconnecting {
                    ProgressView()
                        .tint(tint)
                } else {
                    Image(systemName: icon)
                        .font(.title3)
                        .foregroundStyle(tint)
                }
            }
            .frame(width: 24)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Button("Retry", action: onRetry)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private var icon: String {
        switch notice {
        case .offline: "wifi.slash"
        case .reconnecting: "arrow.triangle.2.circlepath"
        case .delayed: "clock.badge.exclamationmark"
        case .unavailable: "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch notice {
        case .reconnecting, .delayed: .orange
        case .offline, .unavailable: .red
        }
    }

    private var title: String {
        switch notice {
        case .offline: "You're offline"
        case .reconnecting: "Reconnecting…"
        case .delayed: "Live prices delayed"
        case .unavailable: "Market data unavailable"
        }
    }

    private var message: String {
        switch notice {
        case .offline:
            "Trading is paused. Your portfolio uses the last known price until you reconnect."
        case .reconnecting:
            "Live prices will be back in a moment. Trading is paused until then."
        case .delayed:
            "We couldn't reach the price feed. We'll keep trying automatically, or tap Retry."
        case .unavailable(regionBlocked: true):
            "Binance isn't reachable from your region or network. Try another network or a VPN."
        case .unavailable(regionBlocked: false):
            "Prices couldn't be loaded. We'll keep trying in the background."
        }
    }
}

#Preview {
    VStack {
        ConnectionBanner(notice: .offline) {}
        ConnectionBanner(notice: .reconnecting) {}
        ConnectionBanner(notice: .delayed) {}
        ConnectionBanner(notice: .unavailable(regionBlocked: true)) {}
    }
    .padding()
}
