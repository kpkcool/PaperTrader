/// How long to wait before reconnecting: exponential backoff with jitter.
///
/// Attempt 1 waits about 1s, then 2s, 4s, 8s, 16s, then 30s from then on. Each delay is multiplied by
/// a random factor between 0.5 and 1.0 (jitter), so many clients that dropped at the same moment
/// do not all reconnect at the same instant.
public struct ReconnectBackoff: Sendable {
    public var initial: Duration
    public var maximum: Duration

    public init(initial: Duration = .seconds(1), maximum: Duration = .seconds(30)) {
        self.initial = initial
        self.maximum = maximum
    }

    /// - Parameters:
    ///   - attempt: 1 for the first retry.
    ///   - jitter: a random value in 0.5...1.0 (clamped to that range). Injected so tests are predictable.
    public func delay(forAttempt attempt: Int, jitter: Double) -> Duration {
        // Cap the exponent: 2^16 seconds is far above any sensible maximum, and it keeps the shift from overflowing.
        let exponent = min(max(attempt - 1, 0), 16)
        let uncapped = initial * (1 << exponent)
        let capped = min(uncapped, maximum)
        let factor = min(max(jitter, 0.5), 1.0)
        return capped * factor
    }
}
