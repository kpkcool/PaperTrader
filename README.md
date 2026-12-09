# PaperTrader

A BTC/USD paper trading simulator for iOS (Swift 6, SwiftUI, iOS 17+).

> Work in progress. Build/run steps, architecture and edge cases will be filled in as the project develops.

## Requirements

- Xcode 16 or later (Swift 6 toolchain)
- iOS 17.0+ (iPhone and iPad)

## Key decisions

### Swift 6 language mode (strict concurrency) on every target
The app combines a live WebSocket price stream, a REST candle fetch and user-initiated trades that move money between two wallets. The worst bug in that setup is a data race on wallet state (e.g. a double tap spending the same balance twice). Swift 6 mode makes the compiler reject unsafe cross-thread access, and order execution is serialized through an actor.

### App target defaults to `@MainActor` isolation
The app target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (Xcode's default for new app targets). This is deliberate: the app target contains only SwiftUI views and `@Observable` view models, which must run on the main actor anyway. All business logic, networking and persistence live in the `PaperTraderCore` Swift package, which does **not** use this default, so its isolation (actors, `Sendable` types, `nonisolated` code) is written out explicitly and checked by the compiler.
