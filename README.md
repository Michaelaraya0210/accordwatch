# My Car (AccordWatch project)

A personal OBD2 reader app for Michael's 2018 Honda Accord Hybrid EX, built
around a ZUS Mini (nonda) Bluetooth dongle. SwiftUI, iOS 26, no third-party
dependencies.

## Open and run

1. Open `AccordWatch.xcodeproj` in Xcode 26.
2. Signing: both targets use **Automatic** signing with Michael's personal
   team already set in the project. If Xcode ever loses it, select each
   target → Signing & Capabilities → pick the personal team. (Free personal team
   works; the app will need re-signing every 7 days. A paid developer account
   makes it a year and unlocks TestFlight.)
3. Plug your iPhone in (or use it wirelessly), pick it as the run
   destination, press Run. First launch: trust the developer profile in
   Settings → General → VPN & Device Management if iOS asks.
4. No dongle handy? Tools → **Demo mode** on. The whole app runs on
   simulated Accord data, including codes P0301 / P0420 / P2647.

## First real connection

1. Plug the ZUS Mini into the OBD2 port, car on (READY).
2. Tools → **Scan for OBD2 dongle** → tap the dongle (it may show as
   "ZUS", "nonda", "OBDII", or similar).
3. Allow Bluetooth permission. The app initializes the ELM327
   (ATZ/ATE0/ATL0/ATS0/ATH0/ATSP0) and starts polling.
4. Dashboard should show live coolant. If values stay "--", the dongle
   may use an unusual BLE characteristic layout — see Limitations.

## What's in it

- **Dashboard** — 4 styles (switch with the header button or in Tools →
  Dashboard style): **Guardian** (arc-gauge pinned hero + tiles), **Cluster**
  (RPM/speed dials + coolant/fuel bars), **Graph** (pinned-sensor trend
  of the current session with avg/min/max), **Minimal** (one giant
  number). Pinned hero sensor defaults to coolant, long-press to change.
  Codes row, recording indicator, header connect icon (tap = scan/status
  sheet). Liquid Glass cards over a deep-navy backdrop; per-sensor accent
  colors on icons/labels.
- **Sensors** — 6-tile live grid. Premade groups: My Accord, Misfire
  Hunt, Cat Check, VTEC Watch, Hybrid, Road Trip. Edit to pick any 6,
  save your own named groups.
- **Diagnostic** — stored + pending DTCs (Mode 03/07) with plain-English
  descriptions, freeze frame (Mode 02), smog readiness monitors
  (Mode 01 PID 01), clear codes (Mode 04) behind a confirmation.
- **Tools** — connection management + demo toggle, recorded drives with
  **Send to AI** bundles (last drive / since last send / 7 days / 30 days /
  all) with silent-log instruction + stats, merged CSV export, post-park share
  reminder notification (toggle + 1/3/5/10 min delay; tapping it opens
  Tools → Drives with that drive highlighted), mark-event, car finder,
  battery check, maintenance reminders, Car Info (VIN read via Mode 09,
  include-VIN-in-share off by default), pin sensor picker, alert thresholds.
- **Drive recording** — auto-starts when connected and RPM > 0, samples
  ~1/sec, auto-stops after RPM sits at 0 for 20s or on disconnect. Drives
  persist as JSON in Documents. Parked spot saves when a drive ends.
- **Alerts** — per-sensor warn (amber) / critical (pink + notification)
  thresholds, editable, 10-minute quiet repeat. Defaults: coolant
  225/230°F, LTFT ±10/±18%, voltage 12.4/15.0V, cat temp 1400/1600°F,
  hybrid battery 40/25%.
- **Live Activity** — full-size (.medium) lock screen layout: big hero
  value, status pill, progress bar with amber tick at the warning
  threshold, secondary sensors + codes row. Compact (.small) layout for
  Apple Watch Smart Stack / CarPlay (iOS 26), Dynamic Island
  compact/expanded/minimal. Updates throttled to ~5s, immediate on
  alert. Managed in Tools → Pin sensor (hero + secondaries).

## Design

Dark charcoal, mint/blue accents, pink only for critical alerts. Four-tab
`TabView` — iOS 26 renders the Liquid Glass tab bar natively.

## Project layout

```
AccordWatch/
  AccordWatch.xcodeproj
  AccordWatch/            app target
    AccordWatchApp.swift  entry, TabView, pin picker, shared views
    Models.swift          sensor catalog, groups, alerts, drives, settings
    BLEManager.swift      CoreBluetooth ELM327 client + response parsing
    AppState.swift        polling, demo data, recording, alerts, location
    DashboardView.swift / SensorsView.swift / ScannerView.swift / ToolsView.swift
    LiveActivityManager.swift
    DriveActivityAttributes.swift   (identical copy in widget target)
    Info.plist
  AccordWatchWidgets/     widget / Live Activity extension
    AccordWatchWidgets.swift
    DriveActivityAttributes.swift
    Info.plist
```

Bundle IDs: `com.michaelaraya.accordwatch` and
`com.michaelaraya.accordwatch.widgets`. Deployment target iOS 26.0,
Swift language mode 5.0 (avoids strict-concurrency build errors).

## Known limitations

- **Tested against the real ZUS Mini** (first live connection Dec 27, 2026:
  coolant/LTFT/RPM streaming, codes reading). The BLE client handles the common
  ELM327 BLE layouts (FFF0/FFF1/FFF2, FFE0/FFE1, 18F0/2AF0/2AF1, Nordic
  UART) and falls back to the first notify+write characteristic pair. If
  the ZUS firmware expects a specific handshake, connection may succeed but
  PIDs return nothing — that would need a quick on-car debug session.
- **Poll rate** is round-robin over the sensors on screen; a full 6-tile
  grid plus dashboard tiles updates each value roughly every 1–2 seconds
  over BLE. Demo mode is 1/sec.
- **No oil pressure / oil temperature** — the Accord doesn't expose them
  over standard OBD2, so P2647 is tracked by logging RPM/load when it sets.
- **Misfire counters** are Honda-enhanced PIDs, not standard Mode 01, so
  they aren't read.
- **Live Activity update rate** is capped by iOS (~5s here, frequent-updates
  entitlement declared). It's a glanceable card, not a tachometer.
- **Background recording** relies on the bluetooth-central background mode;
  iOS can still suspend the app on long drives if it's not in the
  foreground — samples may gap. The Live Activity keeps it visible.
- **App icon**: white Honda H on black (Assets.xcassets, 1024).
- VIN decode to year/make/model is manual (fields pre-filled for the
  Accord); the VIN itself is read from the car via Mode 09 PID 02.
