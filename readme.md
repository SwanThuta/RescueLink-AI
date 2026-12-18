# RescueLink AI

RescueLink AI is a disaster response app planned for Android and iOS in Myanmar. A citizen can send an SOS without an account. A rescue team can receive it, see where help is needed, and send back an update. When internet is unavailable, nearby phones can exchange the SOS and response directly or carry them through intermediate phones.

**Stage** — Flutter transport prototype in `codex/flutter-offline-relay`, based on `main`. The first milestone is direct offline Android/iOS test-message exchange. The candidate plugin is `nearby` 0.2.2 (BLE and local Wi-Fi). The priority remains cross-platform offline SOS and acknowledgement relay. Administrator and server features are P1; another team will develop Burmese speech-to-text for later integration.

## Flutter transport prototype

The Flutter project is in `mobile/`. The signed Android debug APK is available at `mobile/build/app/outputs/flutter-apk/app-debug.apk` (version 0.1.0, application label **RescueLink Offline Test**). The prototype sends synthetic test packets and matching application receipts. It keeps a foreground connection log that teammates can copy for debugging. Physical Android/iOS transport tests remain pending.

1. Open `mobile/` in a Flutter-enabled IDE, or run `flutter pub get` from that directory. Use Flutter 3.50 or newer (the prototype uses Flutter 3.50.3). Build the Android debug APK using `flutter build apk --debug`; build and run the iOS target on macOS with Xcode, configured device signing and an attached iPhone.
2. Install the same prototype on each phone. Use a shared test passphrase of at least 12 characters on both devices. Turn mobile data off and disconnect from internet-providing Wi-Fi. Keep the apps open and the radios needed for the selected test enabled.
3. Select **Bluetooth LE only** on both phones for the first test, turn Wi-Fi off, choose **Start receiver** on one and **Find receiver** on the other, and grant requested permissions. Tap **Connect** once a peer appears. On older Android phones, the system may require Location to be enabled for BLE scanning.
4. When connected, send a test message from either phone. The receiver returns a matching receipt. The sender must display **ROUND TRIP OK** before counting the exchange as successful. Repeat in the other direction.
5. Repeat with Android/Android, Android/iPhone with each phone taking the receiver role, and iPhone/iPhone. Try mismatched test passphrases and check that no connection is accepted. Stop and reconnect with matching passphrases; retry any still-pending probe using its original ID.
6. Try hybrid with both radios enabled and local Wi-Fi only on a shared local network without an internet uplink. If something fails, copy and share the connection log from both phones and record their models and OS versions.

The three-phone store-and-forward relay is the next feature after direct transport validation. Real SOS requests, production credentials, and the persistent relay queue are later milestones.

### Free iPhone test installation from Windows

The [unsigned iOS workflow](.github/workflows/ios-unsigned.yml) builds the release-mode device app on a GitHub macOS runner when Flutter files or the workflow change on `codex/flutter-offline-relay`. It packages the arm64 app as an unsigned IPA and uploads the `rescuelink-ios-unsigned` artifact. Open the repository's [Actions tab](https://github.com/SwanThuta/RescueLink-AI/actions), select the successful **Build unsigned iOS IPA** run, download its artifact, and extract the IPA. The verified 0.1.0 test IPA has been extracted locally to `mobile/build/ios/ipa/RescueLink-Offline-Test-0.1.0-unsigned.ipa`. [Successful build and artifact](https://github.com/SwanThuta/RescueLink-AI/actions/runs/50289250503)

Use [Sideloadly](https://sideloadly.io/) on Windows to sign and install the extracted IPA with a free Apple Account. Connect and unlock an iPhone over USB, grant the requested device trust, and enable Developer Mode as prompted. Each tester can use their own Apple Account. Free provisioning expires after seven days, so refresh or re-sign the app before it expires. See [Apple's personal team limitations](https://developer.apple.com/help/account/basics/about-your-developer-account). Internet is needed to sign and install; disable internet after the installation for the Bluetooth-only round-trip test.

## Proposed contest demo

The primary planned contest demonstration is the [three-phone offline relay test](design.md#three-phone-offline-relay-test) with Android and iOS represented. Disable internet access and keep the required radios enabled. Send a guest One-Touch SOS while the citizen and rescue phones are out of direct range. An intermediate phone carries the message to the pre-enrolled test rescue team and returns the signed acknowledgement under the same SOS ID. Also run the four-phone concurrent direct intake test and check reconnects and duplicate handling. Use sample Maubin data and locally enrolled test identities. Server features and speech-to-text integration follow later.

The project scope comes from the supplied RescueLink AI brief and four concept images. Maubin examples are illustrative. The official contest rubric, deadlines, and submission requirements are open pending organizer materials.

## Review files

| File | Purpose |
| --- | --- |
| [spec.md](spec.md) | Product requirements, priorities, and P0 acceptance scenarios |
| [design.md](design.md) | Screen concepts, routing, transport, SOS data, and candidate stack |
| [agent.md](agent.md) | Instructions for updating the project context and for future development |
| [todo.md](todo.md) | Milestones and test checklist |
