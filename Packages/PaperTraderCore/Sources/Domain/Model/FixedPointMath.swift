/// Integer helpers for money conversions.
enum FixedPointMath {
    /// Computes `a × b ÷ divisor` for non-negative inputs, rounded in the given direction.
    ///
    /// The product is computed in 128 bits (`multipliedFullWidth`), so a large intermediate value
    /// like `sats × priceCents` can never overflow; only a *final* result that does not fit in Int64 fails.
    ///
    /// - Returns: `nil` for negative inputs, a divisor ≤ 0, or a result larger than `Int64.max`.
    static func multiplyDivide(
        _ a: Int64,
        _ b: Int64,
        by divisor: Int64,
        rounding: RoundingDirection
    ) -> Int64? {
        guard a >= 0, b >= 0, divisor > 0 else { return nil }

        let product = UInt64(a).multipliedFullWidth(by: UInt64(b))  // (high, low) 128-bit result
        let unsignedDivisor = UInt64(divisor)

        // `dividingFullWidth` crashes if the quotient needs more than 64 bits,
        // which happens exactly when the high half is >= the divisor. Check first.
        guard product.high < unsignedDivisor else { return nil }
        let (quotient, remainder) = unsignedDivisor.dividingFullWidth(product)

        var result = quotient
        if rounding == .up, remainder > 0 {
            let (bumped, overflow) = result.addingReportingOverflow(1)
            guard !overflow else { return nil }
            result = bumped
        }

        guard result <= UInt64(Int64.max) else { return nil }
        return Int64(result)
    }
}
