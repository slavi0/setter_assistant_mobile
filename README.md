# Setter Assistant SaaS

A powerful, high-performance Flutter mobile application designed to act as a seamless companion for lead management and tracking via Google Sheets. Built natively with absolute speed, caching memory, and SaaS scalability in mind.

## 🚀 Core Mechanics

* **Floating Overlay Engine**: Allows users to interact with the application globally across the Android system. Actions like querying the next row or incrementing numeric tracking targets are performed via a floating widget, heavily mapped to system overlays without interrupting workflow.
* **Instant Predict Caching**: The application silently pre-fetches the next 50 target URLs into the background array memory while mapping your last 20 actions onto a session history stack. Swiping back and forth across leads is fully instantaneous (0 network latency).
* **Anti-Bot Traffic Spacing**: A natively configurable throttling system randomized dynamically between 2.5s and 4.5s. It visually locks and greys out the floating UI to physically prevent queue flooding, protecting both the target internet endpoints and your Google Sheets API request quotas.
* **Intelligent Batch Processing**: Row status tracking and highlighting data is natively queued in memory. Instead of sending an internet request per URL, the engine physically flushes packets exactly every 10 actions (or on complete shutdown) to heavily safeguard the cloud.

## 🏗️ Architectural Map

* **`main.dart`**: A beautifully clean UI presentation layer strictly dedicated to Google Authentication rendering and database connection settings.
* **`services/overlay_coordinator.dart`**: The heavy-lifting background core. Mechanically handles the memory arrays, link caches, bot-timing isolation locks, batch flushing, and physical cross-communicate logic.
* **`services/storage_service.dart`**: A fully abstracted disk I/O layer actively isolating `SharedPreferences` logic.
* **`sheets_service.dart`**: Pure operational wrapper handling Google's exact API endpoints, sliding-window payload queries, and bulk transmissions.

## 🛠️ Developer Setup & Launch

1. Clone this repository to your local machine.
2. Ensure you have the current Flutter SDK actively installed.
3. Configure your Google Cloud Console credentials (OAuth 2.0 Web/Android IDs) and align them to the codebase `googleapis`.
4. Execute `flutter pub get` via terminal.
5. Deploy `flutter run` on your physical Android device. *Note: Ensure your device has formally granted "Display Over Other Apps" permission globally.*
