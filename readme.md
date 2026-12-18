# RescueLink AI

RescueLink AI is a disaster response app for Myanmar. A citizen can send an SOS without an account. A rescue team can receive it, see where help is needed, and send back an update. When internet is unavailable, nearby phones can exchange the SOS and response directly or carry them through intermediate phones.

**Stage** — Flutter **Android** development on Windows. The active milestone is offline SOS and acknowledgement relay on Android using simulated virtual devices on the PC, with physical Android testing assigned to team members. iOS remains in the shared codebase for a later milestone. Administrator and server features are P1; another team will develop Burmese speech-to-text for later integration.

## Flutter Android prototype

Version 0.4.0 adds concurrent SOS intake and the full offline rescue progress flow to the existing Android background relay service. Team testing uses `mobile/build/app/outputs/flutter-apk/app-release.apk`; development uses `app-debug.apk` in the same directory. Burmese is the default language; select English in Settings. The app saves guest SOS requests locally, exchanges encrypted messages, stores them for later forwarding and returns signed test-team progress updates. Install 0.4.0 on all participating phones so relays can forward the new status messages.

Build on Windows from `mobile/` with Flutter 3.50.3: `flutter pub get`, `flutter analyze`, `flutter test`, then `flutter build apk --debug`.

### Team testing on Android phones

1. Install the same APK on all phones and open Settings. Use the same shared test passphrase (12 or more characters) on each device. Grant nearby and notification permissions, enable Bluetooth and confirm Background relay service active. Default to Bluetooth LE and power-saving discovery; internet is not needed.
2. On the rescue phone, copy its team public key in Settings. On the citizen phone, import that key as the test rescue team. A relay-only phone needs the shared network passphrase, but does not need the team key.
3. Turn off mobile data and Wi-Fi. On the citizen phone, refresh location if possible and tap SOS. Without a location, the request is still saved. Test direct transfer first, then carry the SOS via the relay phone with citizen and rescue out of direct range.
4. The rescue phone receives the SOS and can select **Acknowledge SOS**, **Mark on the way** and **Mark rescued** in that order. Bring the relay back to the citizen if needed. Confirm the same SOS ID and the latest rescue stage. Try disconnecting before a receipt and reconnecting; requests and updates remain queued.
5. Record phone model, Android version, permissions, discovery/connection stage and the copyable diagnostics when a problem occurs. The older diagnostic interface is available through `flutter run -t lib/probe_app.dart`.

For simultaneous intake, use one rescue phone and three citizen phones. Tap SOS on all citizens close together. Confirm three distinct IDs in the rescue inbox, advance them in a different order, and check that each citizen displays only its own rescue progress. For the offline return-path test, disconnect one citizen before advancing its status, carry the signed updates through a relay, and reconnect. Verify that a later status remains current even when an earlier update arrives afterward.

For the screen-off test, lock the intermediate phone before starting the SOS and carry it between the citizen and rescue phone without unlocking. Confirm the acknowledgement returns after moving it back. Repeat with the rescue or citizen phone locked, toggle Bluetooth off and back on, and confirm that stopping the service from the notification keeps the queue intact. Reopen the app after a system interruption. Record Android versions, elapsed time and battery percentage before/after. Android's filtered low-power BLE scanning is used without holding a permanent CPU or Wi-Fi wake lock; deep sleep and manufacturer policies can still affect operation. Physical testing and endurance remain pending. Automatic gateway upload is planned with the later backend, including server-side deduplication and an authorized encrypted server recipient.

### Simulated offline relay on virtual devices

Use a simulated nearby transport on the PC for deterministic store-and-forward relay tests. Start with independent Dart virtual nodes to keep PC resource use low. The installed Android Emulator 37.3.10 also supports recent virtual networking features, including shared Wi-Fi. Use AVDs for app-level integration testing and separate virtual radio experiments. [Android Emulator networking](https://developer.android.com/studio/run/emulator-networking)

Full planned procedure: [simulated Android virtual-device relay test](design.md#simulated-android-virtual-device-relay-test).

1. Create three independent logical devices (citizen, relay, rescue) in the simulated test process. For app integration, start two AVDs, then add a third when the PC can support it. Install the same debug build on each.
2. Keep public internet off for the SOS path. Use the planned simulated link scheduler or local-only host broker (`10.0.2.2` for the emulator host alias) so only selected pairs can exchange bytes. Keep the citizen and rescue out of direct simulated range throughout.
3. Enable citizen–relay only, send a One-Touch SOS, confirm the citizen shows **Relayed**, then disable that link and confirm the relay still has the queued message after an app restart.
4. Enable relay–rescue only, acknowledge on the rescue device, then disable that link.
5. Enable citizen–relay only. The citizen shows **Acknowledged** only after it verifies the team update under the original SOS ID.
6. Repeat with a simulated drop before a hop receipt in each direction. Record AVD names, API levels, and that the transport was simulated.

Run the physical [three-phone offline relay test](design.md#three-phone-offline-relay-test) after the simulated relay succeeds and three Android phones are available. Until then, use logical-node and emulator results for development and two available phones for real direct-radio checks.

### Deferred iOS milestone

The existing iOS source and [unsigned IPA workflow](.github/workflows/ios-unsigned.yml) remain in the repository for later work. [Previous successful iOS build](https://github.com/SwanThuta/RescueLink-AI/actions/runs/50289250503). The Android plan does not require installing or testing the IPA. The iOS workflow is manual-only for the deferred milestone.

## Proposed contest demo

The primary planned contest demonstration is the three-device offline relay with internet disabled. For development, rehearse it on Android emulators, then on physical Android phones. An intermediate device carries a guest One-Touch SOS to a pre-enrolled test rescue team and returns the signed acknowledgement under the same SOS ID. Also run the four-device concurrent direct intake test and check reconnects and duplicate handling. Use sample Maubin data and locally enrolled test identities. iOS representation, server features, and speech-to-text integration follow later.

The project scope comes from the supplied RescueLink AI brief and four concept images. Maubin examples are illustrative. The official contest rubric, deadlines, and submission requirements are open pending organizer materials.

## Review files

| File | Purpose |
| --- | --- |
| [spec.md](spec.md) | Product requirements, priorities, and P0 acceptance scenarios |
| [design.md](design.md) | Screen concepts, routing, transport, emulator relay test, SOS data, and candidate stack |
| [agent.md](agent.md) | Instructions for updating the project context and for future development |
| [todo.md](todo.md) | Milestones and test checklist |
