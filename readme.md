# RescueLink AI

RescueLink AI is a disaster response app planned for Android and iOS in Myanmar. A citizen can send an SOS without an account. A rescue team can receive it, see where help is needed, and send back an update. When internet is unavailable, nearby phones can exchange the SOS and response directly or carry them through intermediate phones.

**Stage** — Flutter transport prototype in `codex/flutter-offline-relay`, based on `main`. The first milestone is direct offline Android/iOS test-message exchange. The candidate plugin is `nearby` 0.2.2 (BLE and local Wi-Fi). The priority remains cross-platform offline SOS and acknowledgement relay. Administrator and server features are P1; another team will develop Burmese speech-to-text for later integration.

The Android Kotlin `0.3-demo` reference is preserved in `feat/nearby-connections`. Both roles open in Burmese by default, with English available under **Language · ဘာသာစကား**. It saves SOS requests locally and implements Nearby Star direct intake. Mixed hardware testing remains pending and some Android setups have failed.

## Flutter transport prototype

The Flutter project is in `mobile/`. The prototype sends synthetic test packets and app-level receipts only. It keeps a foreground connection log that teammates can copy for debugging.

1. Open `mobile/` in a Flutter-enabled IDE, or run `flutter pub get` from that directory. Use Flutter 3.50 or newer (the prototype uses Flutter 3.50.3). Build the Android debug APK using `flutter build apk --debug`; build and run the iOS target on macOS with Xcode, configured device signing and an attached iPhone.
2. Install the same prototype on each phone. Use a shared test passphrase of at least 12 characters on both devices. Turn mobile data off and disconnect from internet-providing Wi-Fi. Keep the apps open and the radios needed for the selected test enabled.
3. Select **Bluetooth LE only** on both phones for the first test, turn Wi-Fi off, choose **Start receiver** on one and **Find receiver** on the other, and grant requested permissions. Tap **Connect** once a peer appears. On older Android phones, the system may require Location to be enabled for BLE scanning.
4. When connected, send a test message from either phone. The receiver returns a matching receipt. The sender must display **ROUND TRIP OK** before counting the exchange as successful. Repeat in the other direction.
5. Repeat with Android/Android, Android/iPhone with each phone taking the receiver role, and iPhone/iPhone. Try mismatched test passphrases and check that no connection is accepted. Stop and reconnect with matching passphrases; retry any still-pending probe using its original ID.
6. Try hybrid with both radios enabled and local Wi-Fi only on a shared local network without an internet uplink. If something fails, copy and share the connection log from both phones and record their models and OS versions.

The three-phone store-and-forward relay is the next feature after direct transport validation. The prototype has no rescue requests, production credentials, or persistent relay queue yet.

## Build and try the demo

These instructions refer to the Kotlin `0.3-demo` reference branch.

Open the project folder in Android Studio, sync Gradle, and select the `app` run configuration. Install the debug build on each Android phone using **Run**, with USB debugging authorized on the phone you select. You can install on one phone at a time. Use two phones for a basic exchange or four for the Star test. Each phone needs Google Play services and the same `0.3-demo` build. The first Gradle sync needs internet to resolve dependencies. [Run apps on a hardware device](https://developer.android.com/studio/run/device)

For a command-line build on Windows, run `.\gradlew.bat :app:assembleDebug` or `powershell -File .\build-demo.ps1`. The Gradle APK is `app/build/outputs/apk/debug/app-debug.apk`.

1. Choose **Rescue team** on one phone, allow Nearby access, and open **Show demo team code**. On each citizen phone choose **Citizen → Add demo rescue team**, paste the code, and allow Nearby access. This one-time setup pins the rescue phone’s key. Use the language picker to run one phone in English and another in Burmese.
2. Turn off mobile data and disconnect from any Wi-Fi network that supplies internet. Keep the Bluetooth and Wi-Fi radios enabled and RescueLink open on all phones. The rescue phone advertises and each citizen connects automatically. [Nearby Connections overview](https://developers.google.com/nearby/connections/overview)
3. Tap **SOS**. Start with one citizen, then repeat with three citizens sending within a few seconds. Check for one incident per SOS ID and **Saved by rescue phone** on each citizen phone. Tap **Acknowledge SOS** in a different order on the rescue phone. Check that each citizen sees **Acknowledged** on their own request.
4. Background one citizen app before acknowledging its SOS. Save the acknowledgement on the rescue phone, then reopen the citizen app. Verify that the queued acknowledgement reaches the original SOS and the other phones keep their own statuses. For a separate busy test with four phones, build a debug APK with `MAX_RESCUE_SESSIONS` set to two. Confirm the third citizen’s request waits and reaches the rescue phone once a slot opens.

Sharing location in the SOS is optional. Older Android versions may need location permission for discovery. Use a new test SOS to make the Star test easy to follow.

## Proposed contest demo

The primary planned contest demonstration is the [three-phone offline relay test](design.md#three-phone-offline-relay-test) with Android and iOS represented. Disable internet access and keep the required radios enabled. Send a guest One-Touch SOS while the citizen and rescue phones are out of direct range. An intermediate phone carries the message to the pre-enrolled test rescue team and returns the signed acknowledgement under the same SOS ID. Also run the four-phone concurrent direct intake test and check reconnects and duplicate handling. Use sample Maubin data and locally enrolled test identities. Server features and speech-to-text integration follow later.

The project scope comes from the supplied RescueLink AI brief and four concept images. Maubin examples are illustrative. The official contest rubric, deadlines, and submission requirements are open pending organizer materials.

## Review files

| File | Purpose |
| --- | --- |
| [spec.md](spec.md) | Product requirements, priorities, and P0 acceptance scenarios |
| [design.md](design.md) | Screen concepts, routing, transport, SOS data, and candidate stack |
| [agent.md](agent.md) | Instructions for updating the project context and for future development |
| [todo.md](todo.md) | Milestones, prototype history, and test checklist |
