# PaperTrader

A BTC/USD paper trading simulator for iOS (Swift 6, SwiftUI, iOS 17+).

> Work in progress. Build/run steps, architecture and edge cases will be filled in as the project develops.

## Requirements

- Xcode 16 or later (Swift 6 toolchain)
- iOS 17.0+ (iPhone and iPad)

## Build & run

1. Open `PaperTrader.xcodeproj` in Xcode.
2. Select the `PaperTrader` scheme and an iOS 17+ simulator or device.
3. Run (⌘R).

## Running tests

Core logic (money math, trading engine) is tested with Swift Testing and runs in seconds, no simulator needed:

```bash
cd Packages/PaperTraderCore
swift test
```

The same tests can be run in Xcode by selecting the `PaperTraderCore` package scheme and pressing ⌘U.

## Project structure

```
PaperTrader/                 App target: SwiftUI views and view models only
Packages/PaperTraderCore/    Local Swift package, the app's "shared module"
  Sources/Domain/            Models, money types, TradingEngine (Foundation only)
  Sources/Data/              DataLayer module: Binance REST/WebSocket, SwiftData, connectivity
  Sources/UseCases/          TradingService actor and other use cases
  Tests/DomainTests/         Swift Testing unit tests
```

The business logic lives in a local Swift package rather than the app target. It plays the same role as a Kotlin Multiplatform shared module: the UI depends on it, never the other way round, and separate targets let the compiler enforce the layers (`Domain` cannot import networking or persistence).

## Key decisions

### Money is stored as integers, never `Double`
- USD is stored as cents (`USDCents`), BTC as satoshis (`Satoshis`, 1 BTC = 100,000,000), and the price as cents per 1 BTC (`Price`), all `Int64`. Separate types mean dollars and bitcoin cannot be mixed up by accident.
- Binance price strings such as `"97123.45000000"` are parsed digit by digit straight into cents, never through `Double`, so no binary rounding error can enter.
- Conversions (`sats × price ÷ 100,000,000`) compute the intermediate product in 128 bits, so they cannot overflow midway; a result too large for `Int64` returns a typed error instead of crashing.
- Rounding rule: whatever the user receives is rounded down, whatever the user pays is rounded up. A trade can never create money out of rounding.
- `Decimal` is used only to format amounts for display.

### Trading engine is pure
`TradingEngine` takes a wallet, side, amount and the locked live price, and returns the new wallet plus the trade, or a typed `TradeError` (invalid amount, too many decimals, below the $1.00 minimum, insufficient balance, overflow). It does no I/O, so every rule is unit tested.

### Swift 6 language mode (strict concurrency) on every target
The app combines a live WebSocket price stream, a REST candle fetch and user-initiated trades that move money between two wallets. The worst bug in that setup is a data race on wallet state (e.g. a double tap spending the same balance twice). Swift 6 mode makes the compiler reject unsafe cross-thread access, and order execution is serialized through an actor.

### App target defaults to `@MainActor` isolation
The app target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (Xcode's default for new app targets). This is deliberate: the app target contains only SwiftUI views and `@Observable` view models, which must run on the main actor anyway. All business logic, networking and persistence live in the `PaperTraderCore` Swift package, which does **not** use this default, so its isolation (actors, `Sendable` types, `nonisolated` code) is written out explicitly and checked by the compiler.
