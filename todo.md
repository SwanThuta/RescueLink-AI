# RescueLink AI to-do

Current milestone — real Flutter **Android** SOS and relay development on Windows. Verify protocol behavior locally; team members handle physical Android radio testing. iOS is deferred.

[Flutter Android setup](readme.md#flutter-android-prototype) · [Simulated emulator relay](design.md#simulated-android-virtual-device-relay-test) · [Project priorities](spec.md#priorities) · [Design](design.md)

## P0 · Flutter Android transport and emulator simulation

- [x] Create the Flutter branch from `main` and transfer the planning files.
- [x] Install Flutter 3.50.3 and initialize the Android/iOS project in `mobile/` on Windows. Treat iOS tree as inactive for this milestone.
- [x] Implement the foreground Android test-message/receipt prototype with BLE-only, local Wi-Fi and hybrid modes, a shared test passphrase, and copyable connection diagnostics. Flutter analysis and packet tests pass.
- [x] Build and verify the signed Android transport APK (version 0.1.0).
- [x] Build and verify the signed Android SOS and relay APK (version 0.2.0). Flutter analysis and the protocol tests pass.
- [x] Build and verify the signed Android 0.3.0 release APK with the connected-device foreground service. Analysis and all four automated tests pass.
- [x] Build and verify the signed Android 0.4.0 release APK with concurrent intake and all rescue statuses. Flutter analysis and all seven automated tests pass.
- [ ] Define and implement a simulated transport for independent Dart test nodes, with a controllable contact matrix, clock, message loss, duplicate delivery, and reconnects. Share the production send/receipt/retry interfaces.
- [x] Run the three-node protocol test with separate stores and identities, a lost SOS hop receipt, persisted relay restart, duplicate reports and out-of-order response delivery.
- [ ] Create two named Android AVDs on the Windows PC, install the debug APK, and add a third (`CitizenA`, `RelayB`, `RescueC`) if resources permit. Connect AVDs through the planned local-only debug transport. Try the existing probe over virtual local Wi-Fi separately.
- [ ] Run the two-emulator direct rehearsal: round trip, reverse direction, disconnect-before-receipt retry, mismatched identity rejected.
- [ ] Run the [simulated three-device relay test](design.md#simulated-android-virtual-device-relay-test) on logical nodes and then AVDs as available. A and C never share a link; B carries the SOS and acknowledgement. Check **Relayed** and **Acknowledged**, and persistence after restarting the relay.
- [ ] Repeat the simulated relay with a disconnect before a hop receipt in each direction. Confirm original IDs and a single incident plus a single update.
- [x] Implement bounded nearby session admission, per-peer send queues and independent rescue incident actions. Test connection reservations and four-device logical concurrent intake, including duplicates and out-of-order updates.
- [ ] Validate the `nearby` plugin on **physical Android** phones: discovery, peer identity, bytes, receipts, disconnect callbacks, and multiple connections. Custom native integration is outside the current plan.
- [ ] Test physical Android–Android with internet disabled. Record device models, OS versions, permissions, and failure stages. Include mismatched passphrases, disconnection, and retry. Compare several Android models before choosing the radio transport.

## P0 · Flutter One-Touch SOS and local storage (Android)

- [x] Implement citizen and rescue screens, guest SOS, stable IDs, optional GPS, and a persistent outbox using Flutter/Dart and sqflite/SQLite.
- [x] Implement Burmese and English localization, with Burmese default, English fallback, separate typography and wrapping.
- [ ] Team review of Burmese wording and rendering at normal and large text sizes on Android phones.
- [x] Implement local test-team enrollment and protected device keys, authenticated message exchange and signed team updates. Keep demo/test identities scoped to the prototype.
- [x] Cache the last permitted GPS fix with its accuracy and capture time; allow SOS without a fresh fix.
- [x] Implement foreground low-power discovery with 2-second scan windows and approximately 8-second rest periods.
- [x] Implement screen-off relay in a user-visible Android connected-device foreground service. Use a native filtered low-power BLE scan, no persistent CPU/Wi-Fi lock, bounded transfer retries, idle-session release and reconnect cooldown.
- [x] Verify separate UI/service database connections, closing and reopening the UI connection, and persistent acknowledgement delivery in the Dart protocol test.
- [ ] Team test screen-off relay, background app switching, notification Stop, Bluetooth toggling and reopening after system interruption on multiple Android phones. Measure battery endurance over a 24–48-hour blackout scenario.
- [x] Verify the protocol saves and delivers an SOS without GPS, and retries after reconnecting with the original ID.
- [ ] Verify permission denial and cached GPS behavior on physical Android phones.
- [ ] When four physical phones become available, run the concurrent offline intake test on Android (one rescue, three citizens). Acknowledge in a different order and confirm each update reaches its original citizen.
- [ ] Exercise a busy rescue phone, pending intake, and reconnecting after acknowledging a disconnected citizen. Confirm saved IDs and independent delivery.

## P0 · Relay SOS requests and acknowledgements offline (Android)

- [x] Implement relay opt-in, automatic peer discovery within the test network, and signed, recipient-encrypted messages.
- [x] Implement a persistent queue for SOS messages, team delivery receipts, and verified rescue updates. Save each message before sending a hop receipt. Enforce expiry, hop limits, storage limits, and duplicate handling.
- [x] Preserve the SOS ID and update ID through reconnects, and route the verified acknowledgement back to the originating citizen. Show **Relayed** after a hop receipt and **Acknowledged** after the verified team response arrives.
- [ ] When three physical Android phones become available, run the [three-phone offline relay test](design.md#three-phone-offline-relay-test). Keep the citizen and rescue phones out of direct range. Move the relay between them to carry the SOS out and the acknowledgement back.
- [ ] Repeat the physical three-phone test with a disconnect before a hop receipt in each direction. Check that retries use the original IDs and leave one incident and one acknowledged update.

## P0 · Offline pilot routing and security

- [ ] Obtain pilot township boundaries and a locally prepared test team directory. Implement offline matching and review the behavior for missing GPS and team unavailability.
- [x] Implement **On the Way** and **Rescued** updates over direct offline and relay paths, with signed update history, per-incident transitions and v0.3 database migration.
- [ ] Team test all three status stages with three simultaneous citizen devices and one rescue phone; repeat with a relay phone carrying updates back to a disconnected citizen.
- [ ] Complete P0 access controls and data handling for guest status, citizen locations, and relayed messages.

## P0 · Verify the offline Android pilot

- [ ] Run the [P0 acceptance scenarios](spec.md#p0-acceptance-scenarios) with sample incidents and one participating rescue team, using emulator simulation first and physical Android radios second.
- [ ] Record AVD or device names, API or OS versions, simulated vs radio transport, test results, and fixes. Confirm the official contest requirements when organizer materials are available.

## Later · iOS (deferred)

- [ ] Reopen iOS builds, Sideloadly or Xcode signing, and Android–iOS / iOS–iOS radio tests only after the Android emulator and physical-phone relay path is accepted.
- [ ] Resume the existing unsigned iOS IPA workflow in the later iOS milestone. Plan to make its trigger opt-in when workflow changes are authorized. [Previous successful run](https://github.com/SwanThuta/RescueLink-AI/actions/runs/50289250503)

## P1 · Administrator, server, and expanded SOS inputs

- [ ] Plan the private [administrator website](design.md#administrator-website), including who can review applications, approve township coverage, authorize device enrollment, or revoke access. Build the team review queue around organization, township coverage, and person-in-charge details.
- [ ] Define and build backend issuance and renewal of time-limited credentials for approved team devices. Replace the demo team code with offline credential verification and define trust refresh and expiry.
- [ ] Add website controls to revoke one device credential or suspend a whole team. Verify that online access changes immediately and an offline citizen rejects the revoked device after receiving fresh verification data.
- [ ] Review the [local coordinator flow](design.md#local-coordinator-offline-approval). Decide who can act as a coordinator, how their device gets scoped signing authority ahead of time, and what limits apply to temporary credentials.
- [ ] Plan the coordinator's offline tool for in-person team review, device enrollment, temporary credential issuance, and later sync to the administrator website.
- [ ] Run the **offline credential test** with three phones. Pre-authorize the coordinator, take all three phones offline, and start the citizen app with bundled trust keys and an empty team directory. Have the coordinator issue a temporary credential, then verify the SOS and acknowledgement. Repeat with expired or out-of-scope credentials and check that the SOS remains **Pending**.
- [ ] Add online SOS delivery, server-side township matching, and verified rescue status updates through the server. Check that the same SOS arriving online and offline stays one incident.
- [ ] Add gateway upload for any relay phone with internet, encrypted server access, idempotent delivery and persistent retry. Preserve offline delivery and team acknowledgement semantics.
- [ ] Add Burmese text and image SOS flows, including text extraction and image classification. Integrate voice SOS with the other team’s Burmese speech-to-text component. Agree on audio format, invocation, transcript, confidence and failure handling; the other team owns model development. Verify that basic One-Touch SOS still works when AI is unavailable or fails.
- [ ] AI semantic compression that preserves critical facts and uncertainty.
- [ ] Advanced rescue prioritization with team review and override.
- [ ] Full offline audio and image transfer with resume after disconnect.

## P2 · Future

- [ ] Flood prediction with uncertainty and team review.
- [ ] Rescue route planning with closures, flood risk, team resources, and manual review.
