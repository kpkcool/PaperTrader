import Testing
@testable import Domain

/// Builds a price from whole cents, failing the test (not crashing) if it is invalid.
func price(cents: Int64) throws -> Price {
    try #require(Price(centsPerBitcoin: cents))
}

let fiftyThousand: Int64 = 5_000_000   // $50,000.00 in cents
let thirtyThousand: Int64 = 3_000_000  // $30,000.00: gives non-terminating divisions, good for rounding tests
