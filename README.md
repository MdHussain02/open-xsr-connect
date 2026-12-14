# Open-XSR-Connect

Open-XSR-Connect is an independent, local-first Flutter app (Android/iOS) for Yamaha motorcycles with a Y-Connect CCU (`YCCU_`). It connects directly over Bluetooth Low Energy (Nordic UART / MotoCon protocol) — no account, no cloud, and ride data stays on-device.

> Independent project, not affiliated with or endorsed by Yamaha. No firmware updates, cloud sync, or account features. Use at your own risk.

## Disclaimer & Trademark Notice
- This app is for **personal, non-commercial use only**. It is not sold, monetized, or distributed as an official product.
- **Yamaha**, **Y-Connect**, and related names/marks are trademarks of Yamaha Motor Co., Ltd. This project is not affiliated with, endorsed by, or sponsored by Yamaha.
- The **logos, icons, brand images, and other assets** in this repository (including `assets/brand/`) are used for identification/personal-use purposes only and remain the property of their respective owners (Yamaha / rights holders). They are **not** covered by this project's open-source code license. If you fork or redistribute this project, remove or replace these assets unless you have permission from the rights holder.

## Features
- BLE scan/connect and pairing via under-seat QR code or manual CCU ID + pairing key
- Live dashboard (speed/RPM/fuel/coolant/odo) and GPS-based ride recording with local history
- Ride map & parking location (OpenStreetMap)
- Phone call/message/battery forwarding to the bike meter
- Built-in simulator for testing without hardware

## Status
- Real-bike telemetry decoding is WIP (protocol frame mapping pending); pairing/connection and meter forwarding are the main real-hardware paths.

## Architecture

```
lib/
  core/        theme, router (go_router shell), shared widgets
  ble/         ble_constants, telemetry models, VehicleLink, reactive_ble impl, frame codec
  simulator/   SimulatedVehicleLink (runs the app without hardware)
  data/        sembast db, Ride model + repository
  state/       Riverpod providers: link controller, telemetry/status, ride recorder
  features/    connect, dashboard, rides, map, settings
```

State: **Riverpod**. Nav: **go_router**. Storage: **sembast** (pure-Dart, no codegen). Maps: **flutter_map** (keyless OSM). BLE: **flutter_reactive_ble**.

## Run

```bash
flutter pub get
flutter run
```

On the **Connect** tab choose **Simulator** (default) to explore with live fake telemetry, or **My bike** to scan/pair a real vehicle over BLE (scan the QR on the device under the seat, or enter CCU ID + pairing key manually).
