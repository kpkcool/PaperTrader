# PaperTrader

A paper trading simulator for **Bitcoin / US dollar** on iOS. It shows the live Binance market and
lets you buy and sell with a pretend balance of **$10,000**. No real money is used: every trade is
simulated and saved on the device.

Native **Swift 6 + SwiftUI**, iOS 17+, iPhone and iPad. No third-party dependencies.

## Demo

▶️ **[Watch the 35-second demo](docs/images/demo.mp4)**: launch and live price, a buy with its
confirmation, the live portfolio, switching to light mode, the trade history, and a sell.

## Screenshots

| Trade | Portfolio | History | Settings | Offline |
|---|---|---|---|---|
| ![Trade](docs/images/screenshots/trade.png) | ![Portfolio](docs/images/screenshots/portfolio.png) | ![History](docs/images/screenshots/history.png) | ![Settings](docs/images/screenshots/settings.png) | ![Offline](docs/images/screenshots/offline.png) |

The **Offline** screenshot shows network loss: a clear banner, the price greyed out as the last known
price, the cached chart, and trading paused until a live price returns.

## What it does

- **Live chart.** On launch, 1-minute candles are loaded from the Binance REST API and drawn as a
  candlestick (K-line) chart. A WebSocket stream then keeps the price ticking and updates the latest candle.
- **Trading.** You start with $10,000 and 0 BTC. Buy or Sell executes a market order on the device,
  at the exact live price from the WebSocket at the moment you tap. Trades make no network calls.
- **Safe wallets.** Each trade debits one wallet and credits the other in a single database save:
  either both change, or neither does.
- **Live portfolio.** Total value = USD balance + BTC balance × live price, updated with every tick,
  with the gain or loss since the start.
- **History.** Every trade, newest first: side, amount, price, total and time.
- **Kept on the device.** Wallets and history are stored with SwiftData and survive app restarts.
- **US dollars everywhere.** Binance quotes `BTCUSDT`; the app always shows USD.

## Requirements

- Xcode 26 or later (Swift 6.2)
- iOS 17.0 or later, iPhone or iPad (simulator or device)
- An internet connection for market data. See [Region note](#region-note).

## Build and run

1. Clone the repository and open `PaperTrader.xcodeproj`.
2. Select the **PaperTrader** scheme and an iPhone or iPad simulator.
3. Press **⌘R**.

No API key or setup is needed. Binance's market data endpoints are public. To run on a real device,
choose your own team under *Signing & Capabilities*.

## Run the tests

| What | How | Runs |
|---|---|---|
| Core logic: money, engine, Binance decoding, market feed, persistence, trading service | `cd Packages/PaperTraderCore && swift test` | on the Mac in seconds, no simulator |
| App: formatters and Trade view model | Xcode, PaperTrader scheme, **⌘U** | simulator |
| UI smoke test: every tab opens | Xcode, PaperTrader scheme, **⌘U** | simulator |

There are 86 tests in total: 77 in the package (Swift Testing), 8 app unit tests and 1 UI test.
Networking is tested with a fake transport and a fake socket, and persistence with an in-memory
store, so the tests never touch the real network or the real database.

## Architecture in one minute

![PaperTrader architecture](docs/images/architecture.svg)

- The app is **Clean Architecture + MVVM**. All business logic lives in a local Swift package,
  `PaperTraderCore`, split into three modules: **Domain**, **DataLayer** and **UseCases**.
- **Domain** has the rules and depends on nothing but Foundation. The compiler enforces this,
  because each layer is a separate module.
- The **app target** only shows things. Views have no logic; view models map Core state to what
  the screen shows.
- The package plays the same role as a **Kotlin Multiplatform shared module**: the same split
  between shared logic and platform UI, done natively in Swift.

The full explanation, with every flow step by step, is in **[ARCHITECTURE.md](ARCHITECTURE.md)**.

## Key decisions

| Decision | Why |
|---|---|
| **Native Swift / SwiftUI** | The recruiter confirmed a fully native app is acceptable. It shows platform depth, and the shared-module idea is kept through the local package. |
| **Local Swift package for Core** | Same role as a KMP shared module. Layers are separate modules, so the compiler stops the UI or Domain from reaching into networking or the database. `swift test` runs the core tests in seconds. |
| **Money as integers, never `Double`** | USD is stored as cents and BTC as satoshis (`Int64`), each with its own type so they can't be mixed up. Binance price strings are parsed straight into cents. Conversions use 128-bit intermediate maths so they can't overflow, and rounding never favours the user. |
| **Pure `TradingEngine`** | Wallet + side + amount + price in, new wallet + trade (or a typed error) out. No I/O, so every rule is unit tested. |
| **`TradingService` actor** | Orders run one at a time, and an `isBusy` guard covers actor re-entrancy, so a double tap can never spend the same balance twice. The price is locked at the tap. |
| **SwiftData behind a protocol** | First-party, no dependencies. Each trade is one save (wallets and ledger row together, rolled back on failure). The versioned schema allows future migrations. The protocol keeps the database swappable, for example with GRDB. |
| **Swift 6 strict concurrency** | Live price stream, REST and trades all touch shared state. The compiler rules out data races. |
| **`AsyncStream` for live state** | Core publishes snapshots; view models read them in `.task {}`, which cancels automatically when the view goes away. |
| **Swift Charts** | The candlestick chart is built with `RuleMark` wicks and `RectangleMark` bodies. No chart library. |

## Edge cases handled

**Network and live data**
- **Offline at launch:** shows the saved portfolio, valued at the last known price, with an offline
  banner, plus the cached chart if there is one. It reconnects by itself when the network returns.
- **WebSocket drops or goes silent:** reconnects with exponential backoff and jitter (1 s, 2 s,
  4 s … up to 30 s). A silent socket is detected by a 10-second receive timeout.
- **After reconnecting:** reloads the candles to fill the gap, merged by open time with no duplicates.
- **Binance blocked (HTTP 451 / 403):** switches to the `binance.vision` fallback hosts. If those
  fail too, it shows "Market data unavailable in your region".
- **Network changes:** reacts at once through `NWPathMonitor`, and also probes every 10 s in case
  the monitor misses a change.
- **Background / foreground:** closes the socket in the background, then reconnects and refreshes
  the chart on return.
- **Flaky connections:** the banner waits 5 s before showing "Reconnecting…" and says
  "Live prices delayed" after 30 s, so short blips don't flicker on screen.

**Trading**
- **Stale price guard:** Buy and Sell are disabled when the last price is more than 5 s old, with
  "Waiting for live price…" shown on the button. The service checks again when the order runs.
- **Validation:** amount greater than zero, enough balance, at most 2 decimals for USD and 8 for
  BTC, minimum order $1. Each failure has a clear message.
- **Atomic execution:** wallets and the ledger row are written in one save, and rolled back if it fails.
- **Double-tap protection:** orders are serialised by the actor, and the button is disabled while
  an order runs.
- **Locked price:** the order executes at the price shown when the user tapped. The confirmation
  toast shows that price.
- **Quick amounts:** 25 %, 50 %, 75 % and Max of the balance being spent, always rounded down.
- **Enter in USD or BTC:** switching the unit converts the typed amount at the live price.

**Data**
- **First launch:** the wallet is created with $10,000 and 0 BTC exactly once.
- **Reset account:** in Settings, after a confirmation alert.
- **Storage failure:** if the database can't open, the app still works in memory and warns the user.
- **Schema versioning:** `VersionedSchema` + `SchemaMigrationPlan` are ready for future changes.

**UI**
- Loading, empty, error and offline states on every screen.
- The price turns green or red with each tick.
- Dark mode (the default) and light mode, switchable in Settings.
- Dynamic Type, VoiceOver labels on prices, the chart and buttons, and haptics on trades.
- iPhone (portrait) and iPad (side-by-side Trade layout).
- Every string is in a String Catalog (`Localizable.xcstrings`) behind typed `L10n` accessors.

## Region note

Binance is blocked in some countries, for example the US. The app first tries `api.binance.com` and
`stream.binance.com`, then falls back to `data-api.binance.vision` and `data-stream.binance.vision`.
If both are blocked on your network, use a VPN.

## Assumptions

- No trading fees and no slippage: a market order fills completely at the locked live price.
- Minimum order is $1.00. USD amounts have up to 2 decimals and BTC amounts up to 8.
- 1-minute candles; the chart shows the last 60.
- USDT is treated as USD (1 USDT = $1) and labelled USD everywhere.
- One local account per device. There is no login and nothing syncs to a server.

## Known limitations and future improvements

- One market (BTC/USD) and one interval (1 minute). An interval picker and pinch-to-zoom would be next.
- Market orders only. Limit and stop orders would need an order book and a fill engine.
- No crash reporting or analytics. A production release would add them, with user consent.
- No Home Screen widget yet. It could show the portfolio value through an App Group.
- US English only. Adding a language needs only the String Catalog, no code changes.

## Project structure

```
PaperTrader/                     App target (SwiftUI only)
  App/                           @main, AppContainer (dependency wiring), RootView (tabs, lifecycle)
  Stores/                        MarketStore, PortfolioStore: observable app-wide state
  Features/Trade|Portfolio|History|Settings/   One View + one ViewModel per screen
  Components/                    CandlestickChart, ConnectionBanner, Toast, AssetIcon, Card
  Utilities/                     MoneyFormat, L10n, ErrorMessages, AppAppearance
  Localizable.xcstrings          Every user-facing string
  PrivacyInfo.xcprivacy          Privacy manifest
Packages/PaperTraderCore/        Local Swift package = the shared module
  Sources/Domain/                Models, money types, TradingEngine, repository protocols
  Sources/Data/                  DataLayer: Binance REST + WebSocket, SwiftData, connectivity, cache
  Sources/UseCases/              TradingService, LastPriceRecorder
  Tests/                         DomainTests, DataLayerTests, UseCasesTests
PaperTraderTests/, PaperTraderUITests/   App unit tests and UI test
```

## AI usage

AI coding tools were used for help during development. All code was reviewed, tested and
understood, and every design decision can be explained.
