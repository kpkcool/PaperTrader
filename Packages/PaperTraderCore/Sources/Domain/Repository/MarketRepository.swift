/// Source of market data: candle history plus the live price stream.
///
/// The implementation owns reconnecting, fallback hosts and gap filling, so the UI only renders snapshots.
public protocol MarketRepository: Sendable {
    /// A stream of market snapshots. Yields the current snapshot immediately, then every change.
    /// Several screens can subscribe at once. Cancelling the consuming task ends the subscription.
    func updates() async -> AsyncStream<MarketSnapshot>

    /// Starts watching connectivity and streaming. Call when the app becomes active.
    func start() async

    /// Closes the socket and stops reconnecting. Call when the app goes to the background.
    func stop() async

    /// Reconnects now instead of waiting for the next backoff attempt, and reloads candle history.
    /// For the Retry buttons. Does nothing while stopped.
    func retry() async
}
