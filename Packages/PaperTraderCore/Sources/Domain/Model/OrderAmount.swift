/// The amount the user entered, in the unit they chose with the USD ↔ BTC toggle.
public enum OrderAmount: Hashable, Sendable {
    /// "Buy $100 worth" or "sell enough BTC to get $100".
    case usd(USDCents)
    /// "Buy 0.01 BTC" or "sell 0.01 BTC".
    case btc(Satoshis)

    public enum Unit: Sendable, CaseIterable {
        case usd
        case btc
    }

    public var isPositive: Bool {
        switch self {
        case .usd(let amount): amount.isPositive
        case .btc(let amount): amount.isPositive
        }
    }

    /// Parses what the user typed. USD allows up to 2 decimals, BTC up to 8.
    ///
    /// "0" parses fine here; the engine rejects it with `amountMustBePositive`,
    /// so there is a single place that decides what a valid order is.
    public init(parsing text: String, unit: Unit) throws(TradeError) {
        let decimalPlaces = switch unit {
        case .usd: USDCents.decimalPlaces
        case .btc: Satoshis.decimalPlaces
        }

        let minorUnits: Int64
        do throws(DecimalParser.Failure) {
            minorUnits = try DecimalParser.minorUnits(
                from: text, decimalPlaces: decimalPlaces, extraDigits: .reject
            )
        } catch {
            throw TradeError(error)
        }

        switch unit {
        case .usd: self = .usd(USDCents(minorUnits))
        case .btc: self = .btc(Satoshis(minorUnits))
        }
    }
}
