import Domain
import Foundation

/// Fetches candle history over REST, trying each endpoint in turn.
public struct BinanceRESTClient: Sendable {
    /// Sends one request. Injected so tests can fake responses without the network.
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let config: BinanceConfig
    private let transport: Transport

    public init(
        config: BinanceConfig = .default,
        transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }
    ) {
        self.config = config
        self.transport = transport
    }

    /// Fetches the latest `candleLimit` candles, oldest first.
    ///
    /// If a host is blocked (451/403) or unreachable, the next host is tried. If every host is
    /// blocked the error is `regionBlocked`, so the UI can explain it instead of a generic failure.
    public func fetchCandles() async throws(MarketDataError) -> [Candle] {
        guard !config.endpoints.isEmpty else { throw .network }

        var lastError = MarketDataError.network
        var blockedCount = 0
        for endpoint in config.endpoints {
            do throws(MarketDataError) {
                return try await fetchCandles(from: endpoint)
            } catch {
                lastError = error
                if error == .regionBlocked { blockedCount += 1 }
                // Another host can help with a block or a flaky route, not with being offline or bad data.
                let worthTryingNextHost = error == .regionBlocked || error == .network || error == .timedOut
                guard worthTryingNextHost else { throw error }
            }
        }
        throw blockedCount == config.endpoints.count ? .regionBlocked : lastError
    }

    private func fetchCandles(from endpoint: BinanceEndpoint) async throws(MarketDataError) -> [Candle] {
        guard let url = config.klinesURL(for: endpoint) else { throw .invalidData }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        let result: (Data, URLResponse)
        do {
            result = try await transport(request)
        } catch let error as URLError {
            throw MarketDataError(error)
        } catch {
            throw .network
        }
        let (data, response) = result

        guard let http = response as? HTTPURLResponse else { throw .invalidData }
        switch http.statusCode {
        case 200:
            break
        case 403, 451:
            // 451 = "Unavailable For Legal Reasons": Binance blocks some countries (e.g. the US).
            throw .regionBlocked
        default:
            throw .badResponse(statusCode: http.statusCode)
        }

        let rows: [KlineDTO]
        do {
            rows = try JSONDecoder().decode([KlineDTO].self, from: data)
        } catch {
            throw .invalidData
        }

        var candles: [Candle] = []
        candles.reserveCapacity(rows.count)
        for row in rows {
            candles.append(try row.candle())
        }
        return candles
    }
}
