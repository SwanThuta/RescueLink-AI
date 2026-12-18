# RescueLink Android offline SOS app

Flutter/Dart Android application, version 0.3.0. Burmese is the default language, with English available in Settings. The app contains Citizen, Rescue Team, and Settings screens, a persistent SQLite SOS and relay queue, signed/encrypted test-team packets, cached GPS, and a user-visible Android background relay service. The service uses filtered low-power BLE discovery and does not hold permanent CPU or Wi-Fi wake locks.

Run `flutter pub get`, `flutter analyze`, and `flutter test` inside this directory. Build the APK with `flutter build apk --debug` or `flutter build apk --release` for team installation. See the [project README](../readme.md#flutter-android-prototype) for the screen-off and three-phone test instructions. The old diagnostic probe can be launched with `flutter run -t lib/probe_app.dart`. `vendor/nearby/` contains the upstream 0.2.2 package and a small scan-profile patch; its license is included.

Physical Android radio compatibility and battery measurements are team testing tasks. Production team credentials, gateway upload/server, and iOS remain later milestones.
