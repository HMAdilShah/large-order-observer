# Exness Large Order Observer

Flutter web desk for watching large orders on pairs that map to Exness, with browser notifications and pair volume / direction stats.

The Chrome extension under `extension/` still watches Coinglass pages. This Flutter app is the web desk for Exness-focused Hyperliquid letter markets (`@gold`, `@silver`, BTC, indices, FX, and listed stocks).

## Run

```bash
flutter pub get
flutter run -d chrome
```

Release build:

```bash
flutter build web --release
```

Output is in `build/web/`.

## What it shows

- Live large orders from a Hyperliquid wallet, filtered to Exness symbols
- Browser notifications for new orders above your minimum size
- Ranked pair board: buy vs sell flow, day volume, and direction
- Overall follow bias from total buy vs sell flow

## Settings

- Wallet address (default whale book used by the extension)
- Minimum USD size
- Notifications on / off

## Chrome extension

Load `extension/` as an unpacked MV3 extension for Coinglass XAU / XAG / BTC spoken alerts and fill popups. The Flutter desk page includes `meta name="large-order-observer" content="desk"` so the extension desk bridge can attach later.
