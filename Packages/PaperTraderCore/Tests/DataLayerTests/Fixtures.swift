import Foundation
import Testing
@testable import DataLayer
import Domain

/// Two candles as `GET /api/v3/klines` returns them.
let restKlinesJSON = """
[[1765000000000,"97000.00000000","97250.50000000","96900.10000000","97123.45000000","12.34500000",1765000059999,"1198765.43",1234,"6.1","592000.0","0"],
 [1765000060000,"97123.45000000","97300.00000000","97100.00000000","97200.00000000","3.20000000",1765000119999,"311000.0",321,"1.6","155000.0","0"]]
"""

/// A kline stream message updating the second candle above.
let socketKlineJSON = """
{"e":"kline","E":1765000061000,"s":"BTCUSDT","k":{"t":1765000060000,"T":1765000119999,"s":"BTCUSDT","i":"1m","f":1,"L":2,"o":"97123.45000000","c":"97210.99000000","h":"97300.00000000","l":"97100.00000000","v":"3.4","n":330,"x":false,"q":"330000.0","V":"1.7","Q":"165000.0","B":"0"}}
"""

func httpResponse(_ status: Int, for request: URLRequest, body: String = "") throws -> (Data, URLResponse) {
    guard let url = request.url,
          let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
        throw URLError(.badURL)
    }
    return (Data(body.utf8), response)
}

/// Records which hosts were requested, in order.
actor RequestLog {
    private(set) var hosts: [String] = []
    func append(_ host: String) { hosts.append(host) }
}

/// Hands out queued messages, then stays "connected" (silent) until cancelled.
actor MessageQueue {
    private var messages: [String]
    init(_ messages: [String]) { self.messages = messages }
    func next() -> String? { messages.isEmpty ? nil : messages.removeFirst() }
}

struct FakeSocket: WebSocketConnection {
    let queue: MessageQueue

    func receive() async throws -> String {
        if let message = await queue.next() { return message }
        try await Task.sleep(for: .seconds(3_600))
        throw CancellationError()
    }

    func cancel() {}

    var handshakeStatusCode: Int? { nil }
}

func tradeExecution(_ side: TradeSide, _ amount: OrderAmount, priceCents: Int64, wallet: Wallet) throws -> TradeExecution {
    let price = try #require(Price(centsPerBitcoin: priceCents))
    return try TradingEngine().execute(
        side: side, amount: amount, price: price, wallet: wallet,
        executedAt: Date(timeIntervalSince1970: 1_765_000_000)
    )
}
