import Domain
import Foundation

/// One open WebSocket. A protocol so the market feed can be tested with a fake socket.
public protocol WebSocketConnection: Sendable {
    /// Waits for the next text message. Throws when the socket closes or fails.
    func receive() async throws -> String
    /// Closes the socket. Any pending `receive()` then throws.
    func cancel()
    /// HTTP status of the handshake if the server refused it (e.g. 451), otherwise nil.
    var handshakeStatusCode: Int? { get }
}

public typealias WebSocketFactory = @Sendable (URL) -> any WebSocketConnection

/// `URLSessionWebSocketTask` behind `WebSocketConnection`. First-party, no dependency needed.
/// URLSession answers the server's ping frames automatically.
public struct URLSessionWebSocket: WebSocketConnection {
    private let task: URLSessionWebSocketTask

    public init(url: URL, session: URLSession = .shared) {
        task = session.webSocketTask(with: url)
        task.resume()
    }

    public func receive() async throws -> String {
        switch try await task.receive() {
        case .string(let text):
            return text
        case .data(let data):
            return String(decoding: data, as: UTF8.self)
        @unknown default:
            throw MarketDataError.invalidData
        }
    }

    public func cancel() {
        task.cancel(with: .goingAway, reason: nil)
    }

    public var handshakeStatusCode: Int? {
        guard let status = (task.response as? HTTPURLResponse)?.statusCode, status != 101 else { return nil }
        return status
    }
}
