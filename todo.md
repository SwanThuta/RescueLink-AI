# RescueLink AI to-do

Current milestone — build the Flutter two-phone offline transport experiment. Verify Android/iOS direct exchange before beginning multi-hop SOS and acknowledgement relay. The Kotlin `0.3-demo` remains the reference prototype on its existing branch.

[Android Studio and phone test setup](readme.md#build-and-try-the-demo) · [Project priorities](spec.md#priorities) · [Design](design.md)

## Kotlin reference prototype · Historical checks

- [x] Build the citizen and rescue team screens with local SOS and acknowledgement storage.
- [x] Replace manual Bluetooth pairing with in-app Nearby discovery and build the signed `0.2-demo` APK.
- [x] Confirm one tester's two-phone setup can send a guest One-Touch SOS and receive its acknowledgement over Nearby Connections with internet off.
- [x] Confirm the exchange can resume after a disconnect on the working setup.
- [x] ~~Retest the second tester's blocked setup on `0.2-demo`.~~ Deferred to next-build compatibility testing. Cause unconfirmed.
- [x] ~~Retest the third tester's blocked setup on `0.2-demo`.~~ Deferred to next-build compatibility testing. Cause unconfirmed.

### Kotlin localization reference

- [x] Implement the [Burmese and English i18n plan](design.md#p0-burmese-and-english-localization) for both One-Touch screens and the offline status flow. Set Burmese as the default with English fallback and separate typography.
- [ ] Review Burmese emergency wording with a native speaker and rescue team, then run the two-phone test with each phone set to a different language.
- [ ] Check line wrapping, Myanmar glyphs, and TalkBack on phones at normal and large text sizes.

### Kotlin Nearby Star reference

- [x] Implement the [Nearby Star flow](design.md#multi-device-sos-intake-in-nearby-star-mode) with the rescue phone as the hub and a separate session for each citizen.
- [x] Save incoming requests independently and send a delivery receipt after saving. A repeat with the same SOS ID and originating device uses the existing incident.
- [x] Handle a busy rescue phone. Keep unconfirmed SOS requests **Pending**, stagger retries, and accept waiting phones as slots open.
- [x] Persist each acknowledgement with its update ID, SOS ID, and originating device identity. Retry when the same verified device reconnects.
- [x] Assemble the signed `0.3-demo` APK and check the Star session registry for peer isolation, capacity, and reconnect behavior.
- [ ] Record the unresolved Kotlin hardware compatibility failures; retain the successful baseline and the pending hardware checks for comparison.

## P0 · Flutter cross-platform transport validation

- [x] Create a separate Flutter branch from `main`, transfer planning files and retain the Kotlin reference branch.
- [x] Install Flutter 3.50.3 and initialize the Android/iOS project in `mobile/` on Windows.
- [ ] Arrange a macOS/Xcode build environment for signed iOS phone tests; confirm how teammates will receive test builds.
- [ ] Validate the `nearby` plugin experiment for interoperable Android/iOS discovery, peer identity, bytes, receipts, disconnect callbacks, and multiple connections. Custom native integration is outside the current plan.
- [x] Implement the foreground test-message/receipt prototype with BLE-only, local Wi-Fi and hybrid modes, a shared test passphrase, and copyable connection diagnostics. Flutter analysis and packet tests pass.
- [ ] Test Android–Android, Android–iOS in both directions, and iOS–iOS. Disable internet, keep required radios enabled, and record device models, OS versions, permissions and failure stages. Include mismatched passphrases, disconnection and retry.
- [ ] Retest previously blocked Android phone setups against this prototype. Compare actual results before committing to the transport.

## P0 · Flutter One-Touch SOS and local storage

- [ ] Port citizen and rescue screens, guest SOS, stable IDs, optional GPS, and persistent outbox to Flutter/Dart and Drift/SQLite.
- [ ] Port Burmese and English localization, with Burmese default, English fallback, separate typography, wrapping and accessible labels. Review wording and rendering at normal and large text sizes across both platforms.
- [ ] Implement local test-team enrollment and protected device keys, authenticated message exchange and signed team updates. Keep demo/test identities scoped to the prototype.
- [ ] Check that SOS saving works with missing GPS or permission denial. Retry after reconnecting with the original ID.
- [ ] Run the four-phone offline Star/concurrent-intake test with one rescue phone and three citizens, including both platforms. Acknowledge requests in a different order and confirm each update reaches its original citizen.
- [ ] Exercise a busy rescue phone, pending intake, and reconnecting after acknowledging a disconnected citizen. Confirm saved IDs and independent delivery.

## P0 · Relay SOS requests and acknowledgements offline

- [ ] Define relay opt-in, how phones discover and recognize eligible peers, and how they protect SOS details and team responses while forwarding.
- [ ] Plan a persistent queue for SOS messages, team delivery receipts, and verified rescue updates. Save each message before sending a hop receipt. Define expiry, hop limits, storage limits, and duplicate handling.
- [ ] Preserve the SOS ID and update ID through reconnects. Route the verified acknowledgement back to the originating citizen. Show **Relayed** when an intermediate phone saves the SOS and **Acknowledged** after the verified team response arrives.
- [ ] Run the [three-phone offline relay test](design.md#three-phone-offline-relay-test) with one citizen, one relay, and one pre-enrolled test rescue phone; include Android and iOS. Keep the citizen and rescue phones out of direct range. Move the relay between them to carry the SOS out and the acknowledgement back.
- [ ] Repeat the three-phone test with a disconnect before a hop receipt in each direction. Check that retries use the original IDs and leave one incident and one acknowledged update.

## P0 · Offline pilot routing and security

- [ ] Obtain pilot township boundaries and a locally prepared test team directory. Implement offline matching and review the behavior for missing GPS and team unavailability.
- [ ] Deliver **On the Way** and **Rescued** updates over direct offline and relay paths. Verify that late or repeated updates leave the correct status visible.
- [ ] Complete P0 access controls and data handling for guest status, citizen locations, and relayed messages.

## P0 · Verify the offline pilot

- [ ] Run the [P0 acceptance scenarios](spec.md#p0-acceptance-scenarios) with sample incidents and one participating rescue team.
- [ ] Record device models, OS versions, test results, and fixes from the pilot. Confirm the official contest requirements when organizer materials are available.

## P1 · Administrator, server, and expanded SOS inputs

- [ ] Plan the private [administrator website](design.md#administrator-website), including who can review applications, approve township coverage, authorize device enrollment, or revoke access. Build the team review queue around organization, township coverage, and person-in-charge details.
- [ ] Define and build backend issuance and renewal of time-limited credentials for approved team devices. Replace the demo team code with offline credential verification and define trust refresh and expiry.
- [ ] Add website controls to revoke one device credential or suspend a whole team. Verify that online access changes immediately and an offline citizen rejects the revoked device after receiving fresh verification data.
- [ ] Review the [local coordinator flow](design.md#local-coordinator-offline-approval). Decide who can act as a coordinator, how their device gets scoped signing authority ahead of time, and what limits apply to temporary credentials.
- [ ] Plan the coordinator's offline tool for in-person team review, device enrollment, temporary credential issuance, and later sync to the administrator website.
- [ ] Run the **offline credential test** with three phones. Pre-authorize the coordinator, take all three phones offline, and start the citizen app with bundled trust keys and an empty team directory. Have the coordinator issue a temporary credential, then verify the SOS and acknowledgement. Repeat with expired or out-of-scope credentials and check that the SOS remains **Pending**.
- [ ] Add online SOS delivery, server-side township matching, and verified rescue status updates through the server. Check that the same SOS arriving online and offline stays one incident.
- [ ] Add Burmese text and image SOS flows, including text extraction and image classification. Integrate voice SOS with the other team’s Burmese speech-to-text component. Agree on audio format, invocation, transcript, confidence and failure handling; the other team owns model development. Verify that basic One-Touch SOS still works when AI is unavailable or fails.
- [ ] AI semantic compression that preserves critical facts and uncertainty.
- [ ] Advanced rescue prioritization with team review and override.
- [ ] Full offline audio and image transfer with resume after disconnect.

## P2 · Future

- [ ] Flood prediction with uncertainty and team review.
- [ ] Rescue route planning with closures, flood risk, team resources, and manual review.
