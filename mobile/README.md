# RescueLink Android offline SOS app

Flutter/Dart Android application, version 0.2.0. Burmese is the default language, with English available in Settings. The app contains Citizen, Rescue Team, and Settings screens, a persistent SQLite SOS and relay queue, signed/encrypted test-team packets, cached GPS, and foreground nearby discovery with power-saving scan windows.

Run `flutter pub get`, `flutter analyze`, and `flutter test` inside this directory. Build the APK with `flutter build apk --debug`. See the [project README](../readme.md#flutter-android-prototype) for the installation and three-phone test instructions. The old diagnostic probe can be launched with `flutter run -t lib/probe_app.dart`.

Physical Android radio compatibility and battery measurements are team testing tasks. Production team credentials, gateway upload/server, and iOS remain later milestones.
