Open-XSR-Connect  is an independent, local-first Flutter app (Android/iOS) for Yamaha motorcycles with a Y-Connect CCU (YCCU_). It connects directly over Bluetooth Low Energy (Nordic UART / MotoCon protocol) — no account, no cloud, and ride data stays on-device.
Features
- BLE scan/connect and pairing via under-seat QR code or manual CCU ID + pairing key
- Live dashboard (speed/RPM/fuel/coolant/odo) and GPS-based ride recording with local history
- Ride map & parking location (OpenStreetMap)
- Phone call/message/battery forwarding to the bike meter
- Built-in simulator for testing without hardware
Status
- Real-bike telemetry decoding is WIP (protocol frame mapping pending); pairing/connection and meter forwarding are the main real-hardware paths.
- Independent project, not affiliated with or endorsed by Yamaha. No firmware updates, cloud sync, or account features. Use at your own risk.
