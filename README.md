# Exness Large Order Observer

Flutter web desk that auto-watches large orders on Exness-mapped pairs. No wallet entry. It ranks which pairs have the highest volume and which direction to focus.

## Live link

https://hmadilshah.github.io/large-order-observer/

## What it shows

- Live large orders from Exness-mapped Hyperliquid books
- Focus alerts: which pairs to watch, buy/sell direction, day volume
- Volume board ranked by flow and day volume
- Browser notifications for new large walls (optional toggle)

## Local run

```bash
flutter pub get
flutter run -d chrome
```

## Chrome extension

`extension/` still watches Coinglass XAU / XAG / BTC. The Flutter page is marked as the desk for a later bridge.
