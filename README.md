# Open-XSR-Connect

Open-XSR-Connect is an independent, local-first Flutter app (Android/iOS) for Yamaha motorcycles with a Y-Connect CCU (`YCCU_`). It connects directly over Bluetooth Low Energy (Nordic UART / MotoCon protocol) — no account, no cloud, and ride data stays on-device. The map and petrol prices need the internet (see below).

> Independent project, not affiliated with or endorsed by Yamaha. No firmware updates, cloud sync, or account features. Use at your own risk.

## Disclaimer & Trademark Notice
- This app is for **personal, non-commercial use only**. It is not sold, monetized, or distributed as an official product.
- **Yamaha**, **Y-Connect**, and related names/marks are trademarks of Yamaha Motor Co., Ltd. This project is not affiliated with, endorsed by, or sponsored by Yamaha.
- The **logos, icons, brand images, and other assets** in this repository (including `assets/brand/`) are used for identification/personal-use purposes only and remain the property of their respective owners (Yamaha / rights holders). They are **not** covered by this project's open-source code license. If you fork or redistribute this project, remove or replace these assets unless you have permission from the rights holder.

## Features
- BLE scan/connect and pairing via under-seat QR code or manual CCU ID + pairing key
- Connects by itself when the bike is near, even with the app closed, and opens the dashboard (Android)
- Live dashboard (RPM, coolant, intake air, odometer) and GPS-based ride recording with local history
- Map with place search, routes, turn-by-turn guidance with voice, and a parked-bike finder
- Petrol cost per day, week, month and year, and an approximate cost for each planned trip
- Fuel left, estimated from your last fill-up
- Phone call/message/battery forwarding to the bike meter
- App tour that shows how to connect

## Status
- Decoded on an XSR155: RPM and odometer (confirmed), coolant and intake air temperature (offset assumed), speed (unconfirmed), fuel injection (scale estimated).
- Not found: fuel level, gear, battery voltage. Fuel left is therefore an estimate, not a reading from the bike.
- Connecting with the app closed was tested on a phone with a simulated bike, not with a real one yet.
- Turn-by-turn guidance has not been tested on a moving bike yet.

## Online services
- Map tiles, place search and routes: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, through the public tile, Nominatim and FOSSGIS routing servers. They receive the area you view, your searches, and the start and end of a route.
- Petrol prices: Petroleum Planning & Analysis Cell (PPAC), Ministry of Petroleum and Natural Gas, Government of India, through [india-petroleum-api](https://github.com/shrinivas-sn/india-petroleum-api). It receives the name of the nearest big city and a date range.

## Architecture

```
lib/
  core/        theme, router (go_router shell), shared widgets
  ble/         ble_constants, telemetry models, VehicleLink, reactive_ble impl, frame codec
  data/        sembast db, Ride model + repository
  state/       Riverpod providers: link controller, telemetry/status, ride recorder
  features/    connect, dashboard, rides, map, fuel, tour, settings
```

State: **Riverpod**. Nav: **go_router**. Storage: **sembast** (pure-Dart, no codegen). Maps: **flutter_map** (keyless OSM). BLE: **flutter_reactive_ble**.

## Run

```bash
flutter pub get
flutter run
```

On the first launch the app tour shows how to connect. Turn the ignition on, open **Connect** and scan the QR label on the device under the seat, or enter the CCU ID and pairing key by hand.

To have the app connect while it is closed, open **Settings**, then **Connect automatically**, and allow what it lists. Android shows a small notification while the app waits for the bike.
