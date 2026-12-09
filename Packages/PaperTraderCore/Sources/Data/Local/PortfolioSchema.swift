import Foundation
import SwiftData

/// Version 1 of the on-device schema.
///
/// Versioned from day one: a future change (e.g. adding fees to trades) becomes a `PortfolioSchemaV2`
/// plus a migration stage, instead of breaking the stores already on users' phones.
/// Amounts are stored as Int64 minor units, the same as in Domain, so nothing is lost on save.
enum PortfolioSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [WalletRecord.self, TradeRecord.self] }

    /// The single wallet row: both balances live in one row so one save always updates both.
    @Model
    final class WalletRecord {
        var usdCents: Int64
        var satoshis: Int64
        /// Last live price seen, for showing the portfolio value when the app starts offline.
        var lastPriceCents: Int64?
        var lastPriceReceivedAt: Date?

        init(usdCents: Int64, satoshis: Int64) {
            self.usdCents = usdCents
            self.satoshis = satoshis
        }
    }

    /// One row of the trade ledger.
    @Model
    final class TradeRecord {
        @Attribute(.unique) var tradeID: UUID
        /// `TradeSide.rawValue` ("buy" / "sell").
        var side: String
        var satoshis: Int64
        var usdCents: Int64
        var priceCents: Int64
        var executedAt: Date

        init(tradeID: UUID, side: String, satoshis: Int64, usdCents: Int64, priceCents: Int64, executedAt: Date) {
            self.tradeID = tradeID
            self.side = side
            self.satoshis = satoshis
            self.usdCents = usdCents
            self.priceCents = priceCents
            self.executedAt = executedAt
        }
    }
}

/// Lists every schema version in order, and how to migrate between them. Only V1 exists so far.
enum PortfolioMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [PortfolioSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

typealias WalletRecord = PortfolioSchemaV1.WalletRecord
typealias TradeRecord = PortfolioSchemaV1.TradeRecord
