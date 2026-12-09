import Foundation
import Network

/// Network reachability from `NWPathMonitor`, as an `AsyncStream`.
public enum NetworkConnectivity {
    /// Yields `true` when the device has a usable network path and `false` when it loses it.
    /// The first value arrives right after starting. Cancelling the consumer stops the monitor.
    public static func updates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                continuation.yield(path.status == .satisfied)
            }
            continuation.onTermination = { _ in
                monitor.cancel()
            }
            monitor.start(queue: DispatchQueue(label: "PaperTrader.NetworkConnectivity"))
        }
    }
}
