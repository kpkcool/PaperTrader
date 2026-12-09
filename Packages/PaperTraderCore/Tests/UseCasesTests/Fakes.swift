import Foundation
import Domain
@testable import UseCases

enum FakeError: Error { case saveFailed }

/// Lets a test hold a fake save "in flight" and release it later.
actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation in
            Task { self.enqueue(continuation) }
        }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }

    private func enqueue(_ continuation: CheckedContinuation<Void, Never>) {
        if isOpen { continuation.resume() } else { waiters.append(continuation) }
    }
}

actor FakePortfolioRepository: PortfolioRepository {
    private(set) var stored = PortfolioSnapshot(wallet: .starting, trades: [], lastKnownPrice: nil)
    private(set) var recorded: [TradeExecution] = []
    private(set) var savedPrices: [PriceTick] = []
    private(set) var isRecording = false
    private var failNextSave = false
    private let gate: Gate?

    init(gate: Gate? = nil) {
        self.gate = gate
    }

    func failNextRecord() { failNextSave = true }

    func load() -> PortfolioSnapshot { stored }

    func record(_ execution: TradeExecution) async throws {
        isRecording = true
        if let gate { await gate.wait() }
        isRecording = false
        if failNextSave {
            failNextSave = false
            throw FakeError.saveFailed
        }
        recorded.append(execution)
        stored = PortfolioSnapshot(wallet: execution.wallet, trades: [execution.trade] + stored.trades,
                                   lastKnownPrice: stored.lastKnownPrice)
    }

    func reset() {
        stored = PortfolioSnapshot(wallet: .starting, trades: [], lastKnownPrice: stored.lastKnownPrice)
    }

    func saveLastKnownPrice(_ tick: PriceTick) {
        savedPrices.append(tick)
    }
}
