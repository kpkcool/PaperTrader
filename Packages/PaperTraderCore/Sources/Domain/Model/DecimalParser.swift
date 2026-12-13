import Foundation

/// Parses plain decimal text such as `"97123.45000000"` or `"0.0025"` into integer minor units.
///
/// It works digit by digit on the string, never through `Double`, so no binary rounding error
/// can creep into a price or an amount. Only `0-9` and one `.` are accepted: no sign, no
/// exponent, no thousands separators.
public enum DecimalParser {
    /// What to do with digits beyond the allowed decimal places.
    public enum ExtraDigits: Sendable {
        /// Fail with `tooManyDecimalPlaces`, unless the extra digits are all zeros. Used for user input.
        case reject
        /// Drop them, which rounds down. Used for Binance prices padded to 8 decimals.
        case truncate
    }

    public enum Failure: Error, Equatable, Sendable {
        case invalidFormat
        case tooManyDecimalPlaces(max: Int)
        case overflow
    }

    /// Example: `minorUnits(from: "12.34", decimalPlaces: 2, extraDigits: .reject)` returns `1234`.
    public static func minorUnits(
        from text: String,
        decimalPlaces: Int,
        extraDigits: ExtraDigits
    ) throws(Failure) -> Int64 {
        guard decimalPlaces >= 0 else { throw .invalidFormat }

        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { throw .invalidFormat }

        let wholePart = parts[0]
        var fractionPart = parts.count == 2 ? parts[1] : Substring()
        // "5." and ".5" are fine (users type them mid-entry); "" and "." are not.
        guard !wholePart.isEmpty || !fractionPart.isEmpty else { throw .invalidFormat }

        if fractionPart.count > decimalPlaces {
            let extra = fractionPart.dropFirst(decimalPlaces)
            // Digits first: "1.23x" is not a number at all, which matters more than its decimal places.
            guard extra.allSatisfy(isASCIIDigit) else { throw .invalidFormat }
            switch extraDigits {
            case .truncate:
                break
            case .reject:
                // "1.500" is still exactly 1.50, so trailing zeros are allowed.
                guard extra.allSatisfy({ $0 == "0" }) else {
                    throw .tooManyDecimalPlaces(max: decimalPlaces)
                }
            }
            fractionPart = fractionPart.prefix(decimalPlaces)
        }

        let padding = String(repeating: "0", count: decimalPlaces - fractionPart.count)
        let digits = String(wholePart) + String(fractionPart) + padding

        var value: Int64 = 0
        for character in digits {
            guard isASCIIDigit(character), let digit = character.wholeNumberValue else {
                throw .invalidFormat
            }
            let (shifted, overflow1) = value.multipliedReportingOverflow(by: 10)
            let (next, overflow2) = shifted.addingReportingOverflow(Int64(digit))
            guard !overflow1, !overflow2 else { throw .overflow }
            value = next
        }
        return value
    }

    /// `isWholeNumber` alone also accepts digits from other scripts (e.g. "٣"), so require ASCII too.
    private static func isASCIIDigit(_ character: Character) -> Bool {
        character.isASCII && character.isWholeNumber
    }
}
