# PaperTrader

A paper trading simulator for **Bitcoin / US dollar** on iOS. It shows the live Binance market and
lets you buy and sell with a pretend balance of **$10,000**. No real money is used: every trade is
simulated and saved on the device.

Native **Swift 6 + SwiftUI**, iOS 17+, iPhone and iPad. No third-party dependencies.

## Demo

<p align="center">
  <img src="docs/images/demo.gif" width="300" alt="PaperTrader demo: live price, buying and selling, portfolio, settings and history">
</p>

Launch and live price, a buy with its confirmation, the live portfolio, switching to light mode, the trade
history, and a sell. ▶️ **[Full-quality video](docs/images/demo.mp4)** (35 seconds).

## Screenshots

<!-- An HTML table so every screenshot gets the same fixed width (Markdown tables size columns by their text).
     368 = 170 × 2796 / 1290, the screenshots' own proportions, so nothing is stretched. -->
<table>
  <tr><th>Trade</th><th>Portfolio</th><th>History</th><th>Settings</th><th>Offline</th></tr>
  <tr><td><img src="docs/images/screenshots/trade.png" width="170" height="368" alt="Trade screen"></td><td><img src="docs/images/screenshots/portfolio.png" width="170" height="368" alt="Portfolio screen"></td><td><img src="docs/images/screenshots/history.png" width="170" height="368" alt="History screen"></td><td><img src="docs/images/screenshots/settings.png" width="170" height="368" alt="Settings screen"></td><td><img src="docs/images/screenshots/offline.png" width="170" height="368" alt="Offline screen"></td></tr>
</table>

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

There are 90 tests in total: 77 in the package (Swift Testing), 12 app unit tests and 1 UI test.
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
- Keeping the logic in its own package is the same idea as a **Kotlin Multiplatform shared module**:
  the rules sit apart from the UI, so they could be shared or moved later without touching the screens.

The full explanation, with every flow step by step, is in **[ARCHITECTURE.md](ARCHITECTURE.md)**.

## Why we built it this way

| Choice | Why |
|---|---|
| **Native Swift and SwiftUI** | The best experience on iPhone and iPad: a native look and feel, Apple's own frameworks (Swift Charts, SwiftData, Swift concurrency), and no third-party libraries to keep up to date. |
| **Business logic in its own Swift package** | The rules, networking and storage live apart from the screens. Each layer is a separate module, so the compiler stops the UI from reaching into the network or the database. The core tests run in seconds with `swift test`. |
| **Money stored as whole numbers** | `Double` can't store most decimal amounts exactly, so balances would slowly drift. We store cents and satoshis as `Int64`, with separate types so dollars and bitcoin can't be mixed up. Binance prices are read straight into cents, conversions can't overflow, and rounding can never create money. |
| **A pure trading engine** | Same input, same output: no network, no database, no clock. Every trading rule is easy to unit test on its own. |
| **One order at a time** | A fast double tap must never spend the same money twice. The `TradingService` actor runs orders one by one, a busy flag closes the gap while an order is saving, and the price is locked at the moment of the tap. |
| **SwiftData behind a protocol** | Built into iOS, so no dependencies. Each trade is a single save: both wallets and the history row change together, or not at all. The versioned schema keeps future updates safe, and the protocol keeps the database replaceable. |
| **Swift 6 strict concurrency** | Live prices, chart updates and trades all happen at the same time. Strict concurrency lets the compiler prove there are no data races. |
| **Live data as `AsyncStream`** | Screens subscribe to live updates and stop automatically when they close, so nothing keeps running in the background by mistake. |
| **Swift Charts for the candlesticks** | Apple's chart framework draws the K-line chart (wicks and bodies), so the app doesn't depend on a chart library. |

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
- **Flaky connections:** a reconnect shows a spinner in the status pill, and the banner only appears
  if it takes over 5 s ("Reconnecting…"), then "Live prices delayed" after 30 s. The timer starts with
  the reconnect itself, so a quick reconnect after time offline never flashes a banner. The first
  connection at launch shows "Connecting…" with no banner.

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
