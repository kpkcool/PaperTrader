# PaperTrader architecture

This document explains how the app is built and how it works. It goes from the big picture down to
each flow, step by step, in plain English. File names are given so you can follow along in the code.

**Contents**
1. [The big picture](#1-the-big-picture)
2. [The layers and their rules](#2-the-layers-and-their-rules)
3. [How the objects are wired](#3-how-the-objects-are-wired)
4. [The flows at a glance](#4-the-flows-at-a-glance)
5. [Each flow in detail](#5-each-flow-in-detail)
6. [Money: why integers](#6-money-why-integers)
7. [Concurrency: who runs where](#7-concurrency-who-runs-where)
8. [Persistence](#8-persistence)
9. [Errors and what the user sees](#9-errors-and-what-the-user-sees)
10. [Testing strategy](#10-testing-strategy)
11. [UI, accessibility and localization](#11-ui-accessibility-and-localization)
12. [Why these choices](#12-why-these-choices)

---

## 1. The big picture

The app has two parts:

- **The app target** (`PaperTrader/`) is everything you see: screens, buttons and the chart. It is
  written in SwiftUI and contains **no business rules**.
- **The Core package** (`Packages/PaperTraderCore/`) is everything the app knows and does: the money
  types, the trading rules, talking to Binance, and saving to the database.

![PaperTrader architecture](docs/images/architecture.svg)

Think of it like a restaurant:
- **Domain** is the recipe book: the rules, which never change depending on who cooks.
- **UseCases** is the chef: it follows the recipes in the right order.
- **DataLayer** is the suppliers and the fridge: Binance brings market data in, and SwiftData stores food for later.
- **The app** is the dining room: it shows the result and takes the orders.

## 2. The layers and their rules

Each layer is a **separate Swift module**. A module can only use what it imports, so the compiler
enforces the rules below. Breaking one is a build error, not just a code-review comment.

| Layer | What it contains | May import | Must never import |
|---|---|---|---|
| **Domain** | Models (`Candle`, `PriceTick`, `Wallet`, `Trade`), money types (`USDCents`, `Satoshis`, `Price`), `TradingEngine`, repository **protocols** | Foundation only | URLSession, SwiftData, Network, SwiftUI |
| **UseCases** | `TradingService` (places orders), `LastPriceRecorder` | Domain | DataLayer, SwiftUI |
| **DataLayer** | `BinanceMarketFeed`, `BinanceRESTClient`, `URLSessionWebSocket`, `SwiftDataPortfolioStore`, `NetworkConnectivity`, `CandleCache` | Domain, Foundation, SwiftData, Network | SwiftUI |
| **App** | Views, ViewModels, Stores, `AppContainer` | everything above | (nothing imports the app) |

Two ideas make this work:

- **Protocols live in Domain, implementations in DataLayer.** For example, Domain says *"I need
  something that can load and record a portfolio"* (`PortfolioRepository`), and DataLayer provides
  it with SwiftData (`SwiftDataPortfolioStore`). UseCases only knows the protocol, so tests can hand
  it a fake, and the database could be swapped without touching the rules.
- **The UI never reaches into the data layer.** Screens talk to Stores. Stores talk to use cases
  and protocols.

## 3. How the objects are wired

Everything is created once, at launch, in **`AppContainer`** (`App/AppContainer.swift`). This is
manual dependency injection. No framework is needed for a graph this small.

```mermaid
flowchart TD
    AC[AppContainer.live] --> BMF["BinanceMarketFeed<br/>(MarketRepository)"]
    AC --> SDS["SwiftDataPortfolioStore<br/>(PortfolioRepository)"]
    AC -->|if the database can't open| IMR[InMemoryPortfolioRepository]
    BMF --> MS[MarketStore]
    SDS --> LPR[LastPriceRecorder] --> MS
    SDS --> TS[TradingService] --> PS[PortfolioStore]
    MS --> VMs["TradeViewModel · PortfolioViewModel"]
    PS --> VMs
    PS --> VM2["HistoryViewModel · SettingsViewModel"]
```

- **`MarketStore`** (`Stores/MarketStore.swift`) holds the one live market subscription, shared by
  every screen. It publishes the latest `MarketSnapshot`: candles, last tick, connection status and
  any history error.
- **`PortfolioStore`** (`Stores/PortfolioStore.swift`) holds the one portfolio (wallet and trades),
  shared by every screen. It is the only way the UI places orders or resets the account.
- **`RootView`** (`App/RootView.swift`) owns the four view models and starts the long-running work
  with `.task {}`: load the portfolio, observe the market, and start or stop the feed with the app's
  lifecycle.

## 4. The flows at a glance

| # | Flow | In one sentence |
|---|---|---|
| 1 | App launch | Build the objects, load or seed the wallet, show cached data, start the market feed. |
| 2 | Live market data | Load candles over REST, then stream live prices over a WebSocket into one shared snapshot. |
| 3 | Placing an order | Lock the price at the tap, validate, compute, save wallets and ledger in one save, show a toast. |
| 4 | Live portfolio value | Recompute USD + BTC × live price on every tick. |
| 5 | Going offline and coming back | Show the last known state, back off, probe, then reconnect and fill the chart gap. |
| 6 | Background and foreground | Close the socket in the background; reconnect and refresh on return. |
| 7 | Reset account | Confirm, then replace everything with a fresh $10,000 wallet in one save. |

## 5. Each flow in detail

### Flow 1: App launch

1. **`PaperTraderApp`** creates `AppContainer.live()` once and keeps it for the app's whole life.
2. The container opens the SwiftData store on disk. If that fails (for example, the disk is full),
   it uses an **in-memory store** instead, and Settings shows a warning that trades won't be saved.
   The app stays usable either way.
3. **`RootView`** appears and starts three tasks:
   - `portfolioStore.load()` → `TradingService.loadPortfolio()` → `repository.load()`. On the very
     first launch the store **creates the wallet with $10,000 and 0 BTC**, exactly once.
   - `marketStore.observe()` starts listening to the market feed's updates.
   - When the app becomes **active**, `market.start()` starts the feed (Flow 2).
4. The feed loads the **candle cache** from disk first, so the chart can appear straight away even
   before the network answers, or with no network at all.
5. Until the first live price arrives, the Trade header shows a grey placeholder of the same size,
   so nothing on the screen jumps when the price appears.

### Flow 2: Live market data

All of this is in **`BinanceMarketFeed`** (`Data/Repository/BinanceMarketFeed.swift`), an actor.

1. **History over REST.** `BinanceRESTClient` calls
   `GET /api/v3/klines?symbol=BTCUSDT&interval=1m&limit=200`. Binance answers with arrays of mixed
   types (numbers and strings), so `KlineDTO` decodes them with an *unkeyed container*. Price strings
   such as `"97123.45000000"` are parsed **straight into cents**, never through `Double`.
2. **Live stream over WebSocket.** `URLSessionWebSocket` opens `/ws/btcusdt@kline_1m`. Each message
   updates the current candle and becomes the new **`PriceTick`** (price and time received).
3. **Merging.** New candles are merged into the series **by open time**: the same minute replaces
   the old candle, and a new minute is appended. Reloading history after a gap never duplicates candles.
4. **Publishing.** Every change produces a new `MarketSnapshot`, which the feed broadcasts to its
   subscribers through an **`AsyncStream`** that keeps only the newest value. A slow screen never
   builds up a queue of old prices.
5. **On screen.** `MarketStore` receives the snapshot on the main actor and works out whether the
   price went up or down (green or red). The Trade screen and chart redraw.
6. **Endpoints.** `BinanceConfig` lists a **primary** host (`api.binance.com`,
   `stream.binance.com:9443`) and a **fallback** (`data-api.binance.vision`,
   `data-stream.binance.vision`). If the primary answers **HTTP 451 or 403** (blocked region),
   the feed moves to the fallback. If both fail, the status becomes "unavailable in your region".
7. **Last known price.** `LastPriceRecorder` saves the latest price to the database **at most once
   every 15 seconds**, so an offline launch can still value the portfolio.

### Flow 3: Placing an order (the most important flow)

```mermaid
sequenceDiagram
    actor User
    participant VM as TradeViewModel
    participant PS as PortfolioStore
    participant TS as TradingService (actor)
    participant E as TradingEngine (pure)
    participant DB as SwiftDataPortfolioStore
    User->>VM: taps "Buy Bitcoin"
    VM->>VM: lock the price = last tick (at the tap)
    VM->>VM: parse amount (USD or BTC, decimals checked)
    VM->>PS: placeOrder(side, amount, tick)
    PS->>TS: placeOrder(...)
    TS->>TS: busy? not loaded? price older than 5 s? → refuse
    TS->>E: execute(side, amount, price, wallet)
    E-->>TS: new wallet + trade, or TradeError
    TS->>DB: record(new wallet, trade): one save
    DB-->>TS: saved (or rolled back → saveFailed)
    TS-->>PS: OrderConfirmation (trade + portfolio)
    PS-->>VM: trade
    VM->>User: toast "Bought 0.0516 BTC at $48,429.48"
```

Step by step:

1. **The button is only enabled when it's safe.** A `TimelineView` re-checks every second. If the
   last price is older than **5 seconds**, the portfolio isn't loaded, or no amount is typed, the
   button is disabled and says why (for example "Waiting for live price…").
2. **The price is locked at the tap.** `TradeViewModel.submit()` reads the latest tick once, before
   anything awaits. Ticks that arrive while the order is being saved can't change the price.
3. **The amount is parsed.** `OrderAmount(parsing:unit:)` turns the text into cents or satoshis.
   It rejects anything that isn't a number, isn't above zero, or has too many decimals
   (2 for USD, 8 for BTC).
4. **`TradingService` checks the situation.** It's an **actor**, so orders run one at a time. It
   refuses the order if:
   - another order or a reset is still being saved (`isBusy`, see [Concurrency](#7-concurrency-who-runs-where)),
   - the portfolio isn't loaded yet,
   - the price is **stale** (older than 5 s), checked again here because time has passed since the tap.
5. **`TradingEngine` does the maths.** It's a pure function: wallet, side, amount and price in;
   new wallet and trade out, or a typed `TradeError`.
   - **Buy:** BTC received = USD × 100,000,000 ÷ price, **rounded down**.
   - **Sell:** USD received = BTC × price ÷ 100,000,000, **rounded down**.
   - When the user types the amount they *receive*, the side they *pay* is **rounded up**.
     Rounding can never create money.
   - It rejects orders under **$1.00**, orders larger than the balance, and results that would overflow.
6. **One save.** `SwiftDataPortfolioStore.record(...)` updates **both wallet balances and inserts
   the ledger row** in a single SwiftData save. If the save fails, it **rolls back**, so nothing
   changes on disk or in memory, and the user sees "The trade couldn't be saved".
7. **Confirmation.** The new portfolio flows back to `PortfolioStore`, so every screen updates. The
   Trade screen clears the amount and shows a **toast with the locked execution price**, with a
   success haptic and a VoiceOver announcement.

### Flow 4: Live portfolio value

1. `PortfolioViewModel` combines two things: the wallet (from `PortfolioStore`) and the price (the
   latest tick from `MarketStore`, or the last price saved to disk if there's no live tick).
2. **Total value = USD balance + BTC balance × price**, computed in integer cents.
3. **Gain / loss = total value − $10,000**, shown green or red with a percentage.
4. The value is labelled honestly: "At the live price $X" when streaming, or
   "Offline · last known price $X, <time>" when not. A stale value is never presented as live.
5. Because both inputs are observable, the screen updates with every tick. No timers are needed.

### Flow 5: Going offline and coming back

```mermaid
stateDiagram-v2
    [*] --> connecting
    connecting --> live: first message
    live --> reconnecting: socket drops / silent for 10 s
    reconnecting --> live: reconnected (history reloaded)
    reconnecting --> reconnecting: retry after 1 s, 2 s, 4 s … 30 s (with jitter)
    live --> offline: NWPathMonitor says no network
    reconnecting --> offline: no network
    offline --> connecting: network back (or a 10 s probe succeeds)
    connecting --> unavailable: HTTP 451/403 on every host
```

1. **Detecting a problem.** Either the socket closes, or it goes **silent for 10 seconds** (a
   receive timeout catches sockets that are dead but never closed), or **`NWPathMonitor`** reports
   no network.
2. **Retrying politely.** The feed waits **1 s, 2 s, 4 s … up to 30 s** between attempts, plus
   random **jitter**, so many phones don't all retry at the same moment.
3. **When offline**, it stops making doomed REST calls (which would fill the logs) and **probes
   every 10 seconds**. This matters because the simulator's network monitor sometimes misses the
   connection coming back.
4. **Coming back.** The first message received proves the connection works. The feed reloads the
   **candle history** to fill the gap and merges it by open time. If that reload fails, it keeps
   retrying every 10 seconds while live.
5. **What the user sees** (`ConnectionBanner`, `ConnectionNotice`):
   - Nothing for the first **5 seconds** of a reconnect, so short blips don't flicker on screen. The timer
     starts when the reconnect starts (`MarketStore.connectingSince`), not when prices stopped, so coming
     back after a long time offline doesn't flash a banner either. The status pill shows a spinner meanwhile.
   - The **first connection** at launch shows "Connecting…" in the pill and no banner: the cached price and
     chart are already on screen, and nothing has dropped.
   - Then **"Reconnecting…"**, and **"Live prices delayed"** after **30 seconds**, with a Retry button.
   - **"You're offline"** when there's no network. The price turns grey as the "last known price",
     and **trading is paused** (the stale price guard).
   - The chart keeps showing the candles it has, with an "Updated <time>" badge, instead of an error.

### Flow 6: Background and foreground

1. `RootView` watches `scenePhase` with `.task(id: scenePhase)`.
2. **Background:** `market.stop()` closes the socket (saving battery and data) and **writes the
   candle cache** to disk.
3. **Foreground (active):** `market.start()` reconnects and reloads the candles missed while away.
4. **Inactive** (for example, Control Center pulled down): streaming continues. It's only a brief pause.
5. Because `.task(id:)` cancels the previous run when the phase changes, start and stop calls never pile up.

### Flow 7: Reset account

1. Settings → **Reset account** → a system alert asks for confirmation (Cancel / Reset).
2. `PortfolioStore.resetAccount()` → `TradingService.resetAccount()` → `repository.reset()` replaces
   the wallet and deletes all trades **in one save**, so a crash can't leave half a reset.
3. Every screen updates from the new portfolio, and a toast confirms "Account reset".

## 6. Money: why integers

Floating point (`Double`) can't represent most decimal amounts exactly. 0.1 + 0.2 isn't 0.3. In a
money app those tiny errors add up, and a balance can drift by a cent. So:

| Type | Stored as | Example |
|---|---|---|
| `USDCents` | `Int64` cents | $10,000.00 → `1_000_000` |
| `Satoshis` | `Int64` satoshis (1 BTC = 100,000,000) | 0.5 BTC → `50_000_000` |
| `Price` | `Int64` cents per 1 BTC | $97,123.45 → `9_712_345` |

- **Separate types** mean dollars can't be added to bitcoin by mistake; the compiler refuses.
- **Parsing** (`DecimalParser`) reads Binance's price strings digit by digit into cents. It never
  goes through `Double`.
- **Conversions** (`FixedPointMath.multiplyDivide`) compute `a × b ÷ c` with a **128-bit**
  intermediate value, so even large balances can't overflow midway. A result too big for `Int64`
  becomes a typed error instead of a crash.
- **Rounding** always protects the account: what you receive is rounded down, what you pay is rounded up.
- **Display** formatting (`MoneyFormat`) is the only place `Decimal` is used, and amounts are always
  shown as US dollars.

## 7. Concurrency: who runs where

The app runs in the **Swift 6 language mode with strict concurrency**, so the compiler proves there
are no data races.

| Where | Runs on | Why |
|---|---|---|
| Views, ViewModels, Stores (app target) | **Main actor** (the target's default isolation) | They drive the UI, which must be on the main thread. |
| `BinanceMarketFeed` | **Its own actor** | Owns the socket, retry state and candles; only one task touches them at a time. |
| `TradingService` | **Its own actor** | Orders run one at a time. |
| `SwiftDataPortfolioStore` | **`@ModelActor`** | SwiftData's model context is used from one actor only. |
| `LastPriceRecorder` | **Its own actor** | Throttles saves without races. |
| Domain types | **`Sendable` values** | Safe to pass between actors. |

**The double-tap problem.** Actors are *re-entrant*: while one order is waiting at
`await repository.record(...)`, a second call could enter and read the **old** balance. If both then
saved, the same dollars would be spent twice. `TradingService` closes this gap with an **`isBusy`**
flag: a second order arriving mid-save is refused (`orderInProgress`). The button is also disabled
while executing, but the actor's guard is what makes it safe.

**Live state flows as `AsyncStream`.** View models read it with `for await` inside SwiftUI
`.task {}`, which **cancels automatically** when the view disappears, so nothing leaks.

## 8. Persistence

- **SwiftData**, behind the `PortfolioRepository` protocol (`Data/Local/`).
- **Schema** (`PortfolioSchema.swift`): `WalletRecord` (USD and BTC balances, last known price) and
  `TradeRecord` (id, side, amounts, price, time; the id is **unique**). It's a `VersionedSchema`
  with a `SchemaMigrationPlan`, so a future version can migrate existing users' data.
- **Location:** `Application Support/PaperTrader.store` (the folder is created first).
- **Atomic writes:** each trade or reset is **one save**, rolled back on failure.
- **Candle cache:** a small JSON file in `Caches/` (`CandleCache.swift`). It's only a convenience
  for faster, offline-friendly launches, so iOS may delete it at any time without any harm.
- **Settings:** the appearance choice is stored in `UserDefaults` (declared in the privacy manifest).

## 9. Errors and what the user sees

Core returns **typed errors**; the app turns them into plain sentences (`Utilities/ErrorMessages.swift`).

| Error | Where it comes from | Message (example) |
|---|---|---|
| `TradeError.invalidAmount` | parsing | "Enter a valid number." |
| `TradeError.tooManyDecimalPlaces` | parsing | "BTC amounts can have at most 8 decimal places." |
| `TradeError.belowMinimumOrder` | engine | "The minimum order is $1.00." |
| `TradeError.insufficientUSD / BTC` | engine | "Not enough USD. You have $2,500.00." |
| `TradeError.amountTooLarge` | engine (overflow) | "That amount is too large." |
| `OrderError.stalePrice` | service | "The live price is out of date…" |
| `OrderError.orderInProgress` | service | "Another order is still being processed." |
| `OrderError.saveFailed` | database | "The trade couldn't be saved, so it was not executed…" |
| `MarketDataError` | network | Banner: offline / reconnecting / delayed / unavailable in your region |

Validation errors appear in red **under the order form**, next to the field they're about, with an
error haptic. Network problems appear in the **banner**, because they affect the whole screen.

## 10. Testing strategy

| Suite | Framework | What it proves |
|---|---|---|
| `DomainTests` (44) | Swift Testing | Price parsing, money conversions and rounding, overflow, engine rules (buy/sell maths, minimum, balance, decimals) |
| `DataLayerTests` (25) | Swift Testing | Binance JSON decoding, REST errors (451/403), the market feed with a **fake socket and clock** (history then live, offline, reconnect, history retry), SwiftData save/rollback, candle cache |
| `UseCasesTests` (8) | Swift Testing | `TradingService`: a buy saves wallet and ledger, stale price refused, engine errors passed through, save failure leaves the wallet unchanged, second order mid-save refused (a gate pauses the save), reset; `LastPriceRecorder` saves at most once per interval |
| `PaperTraderTests` (12) | Swift Testing | Formatting, Trade view model (button state, quick amounts), connection banner rules (first connect, reconnect grace and delay, back from offline) |
| `PaperTraderUITests` (1) | XCTest | Every tab opens |

The design makes testing easy: the engine is pure, the network and database sit behind protocols,
and time is injected (`now:`), so tests are fast and never flaky. The package tests run with
`swift test` in seconds, with no simulator.

## 11. UI, accessibility and localization

- **Screens:** Trade (price, chart, order form), Portfolio (wallet card, quick actions, assets),
  History (trades by day), Settings (appearance, reset, data source).
- **Chart:** Swift Charts. `RuleMark` draws the wicks (high to low) and `RectangleMark` the bodies
  (open to close). The last 60 candles are shown, with a dashed live-price line and a price tag on the axis.
- **States:** every screen has loading, empty, error and offline states.
- **Accessibility:** VoiceOver labels describe prices, trends and the chart in full sentences.
  Text uses Dynamic Type, and icons scale with it (`@ScaledMetric`). Trades and errors have haptics.
- **Appearance:** dark by default, light or system selectable. The launch screen matches the dark default.
- **Localization:** every user-facing string is in `Localizable.xcstrings` under a semantic key such
  as `trade.order.buyBitcoin`, reached through typed accessors in `L10n.swift`, for example
  `L10n.Trade.buyBitcoin`. A misspelled name is a compile error. Strings with values use positional
  format specifiers, so a translation can reorder them. Numbers and percentages are formatted with
  `FormatStyle`, not stored as text.
- **App Store readiness:** app icon (light, dark and tinted), launch screen, privacy manifest
  (no tracking, no data collected), export-compliance flag, finance category.

## 12. Why these choices

**Native Swift and SwiftUI.** We wanted the app to feel at home on iPhone and iPad, and to use Apple's
own tools for everything: SwiftUI for the screens, Swift Charts for the candlesticks, SwiftData for
storage, URLSession for the network, and Swift concurrency for live data. That means no third-party
libraries to update or audit, and the compiler checks thread safety for us (Swift 6).

**Logic in its own package.** The screens only show things; all the rules live in `PaperTraderCore`.
This keeps each part small and easy to test: the core tests run on the Mac in seconds, without a
simulator. It also makes the boundaries real: the compiler won't let the UI or the trading rules
reach into networking or the database.

**Whole numbers for money.** It's a trading app, so amounts must be exact. Integers in the smallest
unit (cents, satoshis) never drift, and separate types stop dollars and bitcoin being mixed up.

**Actors for anything shared.** The live feed, the order service and the database each run on their
own actor, so two things can never change the same state at once. That's what makes a double tap
safe and the live price stream reliable.

**The same shape as Kotlin Multiplatform.** Keeping the logic in a separate module is the same idea as
a KMP shared module, so the design translates directly:

| KMP | PaperTrader |
|---|---|
| `shared` module (commonMain) | `PaperTraderCore` Swift package |
| Domain models and use cases in common code | `Domain` and `UseCases` modules |
| Platform-specific networking / DB (expect/actual) | `DataLayer` module behind Domain protocols |
| `Flow` / `StateFlow` | `AsyncStream` / observable stores |
| Coroutines + `Mutex` for serialised work | Actors + the `isBusy` guard |
| SwiftUI / Compose UI consuming shared state | SwiftUI app target consuming Core state |

Because the boundaries already sit in the same places, the logic could move to KMP later without
touching the screens: the view models would stay, and only the package would be replaced.
