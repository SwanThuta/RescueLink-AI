# RescueLink AI design

The interface and architecture below are proposals for implementing [spec.md](spec.md) after context review.

## Flutter Android focus and offline prototype

### Android implementation milestones 0.2.0–0.4.0

- The Burmese-first Flutter app provides Citizen, Rescue Team and Settings screens. English is selectable; language-specific typography and wrapping are used. Each phone can relay regardless of its selected screen. Test teams are enrolled by public key and phones share a test network passphrase. This pilot does not have production credential issuance.
- The Dart relay engine persists incidents, encrypted envelopes and per-peer receipts in SQLite. It uses signed, recipient-encrypted SOS and status envelopes, stable IDs, a 72-hour lifetime and an eight-hop limit. A receipt is produced after the receiver commits its local transaction. Delivery progress and signed team acknowledgement are distinct.
- A phone can save a basic SOS without GPS or an enrolled team. It queues transfer once a team key has been assigned. The app retains the last permitted GPS fix, including accuracy and capture time. Cached fixes may be stale; the interface displays the timestamp and offers a bounded location refresh.
- Version 0.3.0 moves the radio and relay engine to an Android `connectedDevice` foreground service with a separate Flutter isolate and SQLite connection. The UI can close or become invisible without intentionally stopping the relay. The notification offers a Stop action, and the app shows whether the service is active. Reopening the app refreshes the same saved requests and service state.
- Screen-off discovery requires a native advertisement filter. The locally tracked BSD-licensed Nearby 0.2.2 package uses the RescueLink service UUID and Android's low-power scan mode, preserving the filter after GATT connection attempts. Android controls scan duty cycling, replacing the earlier foreground 2/8-second Dart timer. Balanced mode is available for testing.
- Platform references for the screen-off implementation: [Android BLE background communication](https://developer.android.com/develop/connectivity/bluetooth/ble/background) and [Android BluetoothLeScanner behavior](https://developer.android.com/reference/android/bluetooth/le/BluetoothLeScanner).
- The service holds neither a permanent CPU wake lock nor a Wi-Fi lock. It starts transfer retries only while peers are connected, releases idle sessions after approximately 40 seconds, applies reconnect cooldown and limits retries within a session. A 60-second watchdog attempts to recover an interrupted scan or failed radio when Android schedules it. All outstanding envelopes survive service restart in SQLite. No automatic launch is requested at boot or after an app update.
- Android and manufacturer battery policies can suspend or stop even a foreground service; a force-stop requires reopening the app. Android 10–11 background BLE permissions may also limit scan results. Team members must measure screen-off relay reliability and battery endurance before claiming 24–48-hour operation.
- The upstream Universal BLE package still uses its default connectable advertising settings. Measure idle advertising power as well as scanning and transfer power. If needed, evaluate lower advertising frequency with real contact-time measurements.
- Version 0.4.0 reserves up to three nearby session slots across incoming and outgoing handshakes. Each connected peer has an independent serialized message/receipt queue; excess connections retry after a staggered cooldown, and idle sessions release their slots. Direct-recipient envelopes take precedence within each peer's outbox. Physical concurrent BLE capacity remains a team validation task.
- The rescue inbox shows new, responding and rescued counts and independent incident actions. A team progresses a single incident through Acknowledged, On the Way and Rescued. Updates are signed and encrypted to the original citizen and saved atomically with the local stage. Intermediate phones retain and forward them using the original SOS ID and the update's own stable ID.
- SQLite schema v2 stores verified update history with the reported event time and local record time, while the displayed stage only advances. A v0.3 acknowledgement migrates without losing its ID. Legacy timestamps are retained when available. Older app versions do not recognize the new status envelope kinds; all relay participants should install 0.4.0 for the full flow.
- The PC test exercises independent database-backed protocol nodes. Physical radio, multi-device connection limits, GPS behavior and battery measurements are team-member acceptance tests.

### P1 gateway upload

When connectivity becomes available, any participating phone with a stored SOS should attempt an idempotent upload to the central rescue service. The same SOS ID must identify direct offline, relay and gateway arrivals; the server deduplicates them. SOS coordinates, accuracy and capture time remain encrypted during relay. A future version of the packet must support an authorized server recipient so a gateway can upload without reading the citizen's location. A server receipt confirms upload only, while an authenticated rescue team response confirms acknowledgement. Interrupted uploads remain queued with backoff and offline forwarding continues. The gateway requires the P1 backend and authorized server keys, so it is a planned integration.

- Implement the app in Flutter and Dart. **Android on Windows is the current development target.** Share localization, SOS identifiers, persistent storage, and receipt behavior in Dart so iOS can reuse them later.
- Keep radio and simulation behind the same Dart protocol. Retain the `nearby` 0.2.2 experiment for physical Android BLE GATT and local Wi-Fi. Use a [simulated nearby transport](#simulated-android-virtual-device-relay-test) on the PC to exercise relay logic deterministically. Recent emulator releases also support virtual networking and radio simulation; validate those capabilities separately from physical phones. [Android Emulator networking](https://developer.android.com/studio/run/emulator-networking)
- Keep the shared SOS protocol, trust checks, persistent outbox, relay queue, and status lifecycle in Flutter/Dart. Use sqflite/SQLite for persistence. Keep transport endpoints transient and stable device identities independent of them.
- Sequence: two virtual nodes for direct exchange, then three or more for simulated relay and concurrent intake. Run the Android emulator UI with independent app installations as resources allow. Test physical Android–Android exchange whenever two phones are available. Capture node, AVD or device name, API or OS, transport mode, permissions, connection stage, errors and outcome. iOS and mixed-platform radio tests are deferred.
- The P0 prototype uses locally enrolled test team identities and sample township data. Administrator website, server APIs, online delivery, production organization approval, and the local coordinator tool are P1. No online service is a prerequisite for the P0 round trip.
- Develop and test Android on Windows with Android Studio / the Android SDK and multiple AVDs. Physical Android phones remain required for radio validation. Do not treat emulator simulation as proof of BLE or Wi-Fi Direct.

## App screens and references

| Screen or flow | Proposed behavior | Supplied concept |
| --- | --- | --- |
| Citizen home | Burmese-first prompt with a prominent One-Touch SOS, secondary voice/image/text actions, and GPS and Bluetooth readiness. | Images 1 and 2 |
| Citizen status | Show the saved incident and delivery progress, then show the team's latest verified update when received. | Images 1 and 3 |
| Team dashboard and incident details | Show an incident list, map location when available, structured emergency details, information sources, and original content when available. Provide acknowledgement and follow-up status actions. P1 adds a [suggested review priority](#p1-advanced-rescue-prioritization). | Images 1 and 3 |
| Offline relay | In the [P0 multi-hop relay flow](#p0-multi-hop-relay), intermediate phones store an SOS or status update and forward it when the next device is reachable. | Image 4 |

Counts, urgency labels, locations, and example reports shown in the concepts are illustrative. Burmese copy, accessibility, and accidental-tap handling are open for review.

## P0 Burmese and English localization

Start with the One-Touch SOS flow on both phones. Internationalization (i18n) prepares the Flutter app to display either language. Localization supplies the reviewed Burmese and English wording. The interface works offline. Burmese report processing follows its [own P1 flow](#p1-sos-processing-flows).

### Language choice and Flutter resources

- Use **မြန်မာ** by default, with **English** selectable from either role. Save the selection on each device across restarts.
- Port the existing Burmese and English Android string resources to Flutter ARB resources using generated localization. Bundle both languages, use English fallback, and keep protocol/status identifiers independent of translated text.
- Define separate Flutter text styles for Burmese and English. Use 16/15 body-size and 5/2 extra-line-spacing values as initial design targets, then validate appropriate font size, line height, wrapping, expandable buttons, and glyph rendering on Android emulators and physical Android phones with system text scaling. Repeat on iOS when that milestone reopens.
- Keep `sos_id`, team codes, coordinates, timestamps, and status codes stable in storage and messages. For example, an `acknowledged` update always carries the same status code, while each phone shows the wording for its chosen language. Use the report's actual `language` where known independently of the interface language.

### First translation pass

| Area | Text to cover |
| --- | --- |
| Citizen SOS | Role and navigation labels, One-Touch SOS action, optional GPS, Nearby access, and save or retry feedback. |
| Rescue team | Role and incident list, **Acknowledge SOS**, status actions, and whether an update reached the citizen. |
| Delivery and rescue progress | Review the wording for saved locally, pending, delivered to the rescue phone, acknowledged, on the way, and rescued. A reader should be able to tell when a team has actually responded. |
| Accessibility and later features | Translate button descriptions and status announcements with the first screens. Extend the glossary to township names, text and voice prompts, image descriptions, and notifications as those screens are built. |

Ask a native Burmese speaker and a rescue team reviewer to check the emergency wording and status meanings. Retain citizen text as submitted in incident records. Use Unicode Burmese for the app and accepted text path, with a separate legacy Zawgyi decision if pilot devices need it. Evaluate platform Myanmar fonts and a bundled Unicode fallback if target devices show rendering problems. [Unicode guidance on Burmese fonts and legacy encodings](https://www.unicode.org/faq/myanmar.html)

### Test the localized SOS flow

1. Run one phone in Burmese and the other in English with internet disabled. Send and acknowledge the same SOS and verify that both screens display equivalent states under the same SOS ID.
2. Switch the app language while a request is pending. Reopen the app and verify that the language choice and SOS history persist and that transfer can resume if the screen is recreated.
3. Review Burmese rendering on Android emulators and pilot Android phones at normal and large text sizes. Check combining marks, wrapped labels, missing glyphs, and TalkBack labels. Test permission denial, failed delivery, and missing GPS in both languages. Every critical message should have reviewed wording in both resource sets. Repeat VoiceOver checks when iOS work resumes.

## P0 user flows

These flows are planning proposals. Screen labels below describe the intended meaning. Burmese wording and the exact nearby connection controls remain open for review.

### Citizen flow — Create and track an SOS

1. Open the Burmese-first home screen and choose One-Touch SOS to create a preset request without signing in. P1 adds [text, voice, and image SOS](#p1-sos-processing-flows) with AI-derived details when available.
2. Attach GPS coordinates and accuracy if available. If GPS or AI is unavailable, the citizen can still create a basic SOS. The proposed [township matching flow](#p0-township-matching) lets the citizen add a township after saving the request.
3. Open the incident status screen after the app saves the request and assigns its SOS ID. Show **SOS Created**, then **Pending** while it waits for transfer. Reopen this same incident to check progress or retry delivery, using the original SOS ID.
4. Show delivery and rescue progress separately. Apply verified updates according to the [SOS status lifecycle](#sos-delivery-and-rescue-status-lifecycle) so a delayed message cannot make the displayed rescue status go backward.

### Rescue team flow — Receive and respond

1. Enter the Rescue Team view with a locally pre-enrolled test identity in P0. The [team verification flow](#p0-rescue-team-verification-and-basic-security) describes test trust and later production account approval.
2. Open the SOS received directly or through a relay. Review its township and map position when available, the request time, and the reported needs. In P1, label AI-derived details and provide the original report where available.
3. Select **Acknowledge** after reviewing the request. As the response progresses, use **On the Way** and **Rescued** to report the corresponding events. Save each update against the same SOS ID so delivery can continue if the connection drops.
4. Show whether an update is waiting to be sent or has been transferred over the selected path. A team member can reopen the incident and see its latest status while an update is pending delivery to the citizen.

### Online exchange · P1

| Step | Citizen | Rescue team |
| --- | --- | --- |
| 1. Send and route | Send the saved SOS and see server receipt once confirmed. | Receive the incident after the server matches the request to the assigned verified team. |
| 2. Review and respond | See the latest delivery progress while waiting for a team response. | Open the incident, acknowledge it, and send the update through the server. |
| 3. View the update | Receive an alert when available or reopen the SOS to load its latest verified status from the server. | See when the server has accepted the update. Later status updates follow the same path. |

Server receipt confirms that the request reached the server. **Acknowledged** appears after the team explicitly acknowledges the SOS and the citizen receives that update.

### Direct offline exchange — Two nearby devices

| Step | Citizen | Rescue team |
| --- | --- | --- |
| 1. Establish a nearby connection | Use the cached township match when available. If the directory has no match, check credentials presented by nearby teams. The SOS stays pending while the app looks for an eligible team. | Make the Rescue Team device available for nearby exchange and present its credential. |
| 2. Transfer and review | See direct team-device receipt once the receiving device confirms that it saved the SOS. | Receive and open the locally saved SOS. Review the report and select **Acknowledge**. |
| 3. Return the update | Receive the verified status directly and see it under the original SOS ID. | Send the saved status directly to the originating citizen device during the current connection or the next one. |
| 4. Reconnect if needed | Keep the SOS available and show the last verified status received. A request that has yet to transfer continues to show **Pending**. | Keep an unsent update queued until the devices reconnect or an eligible relay can carry it back. P1 adds server delivery. |

P0 supports both [direct offline communication](#p0-direct-offline-communication) and [multi-hop relay](#p0-multi-hop-relay). Either path uses the same SOS ID. When P1 adds online delivery, the same SOS arriving through the server also resolves to that incident.

## P1 SOS processing flows

AI adds information to a citizen's report. SOS creation, location capture, township matching, and delivery can proceed while AI is still running or unavailable. The citizen can send a basic SOS at any point in these flows. One-Touch SOS uses the preset request and bypasses AI entirely.

### Burmese voice SOS

The other team owns development and evaluation of the Burmese speech-to-text component. RescueLink's Flutter team owns recording, the integration interface, SOS storage/delivery, and display. Agree on supported audio format, invocation method (on-device or service), Unicode transcript, optional confidence, errors, and a model version before integration. Speech processing is P1 and must never block the basic P0 SOS.

1. The citizen records a Burmese voice report. If microphone access is denied or recording fails, offer Burmese text or the basic SOS immediately.
2. Transcribe the recording into Burmese, then extract the emergency details present in the transcript, such as the situation, number of people, injuries, or requested help. Keep the recording, transcript, and extracted details identifiable as distinct sources when available.
3. If transcription fails or yields no usable result, send the basic SOS and keep the recording available for sharing where the transport supports it. If transcription succeeds but extraction fails, carry the usable transcript when possible and leave unextracted fields unknown. Mark the transcript as machine-generated.

### Burmese text SOS

1. The citizen types a Burmese report. Keep the text as entered so the rescue team can read it directly.
2. Extract emergency details from the text where the model finds usable information. Show the structured details alongside the original text when both are available.
3. If the model is unavailable, the extraction fails, or it yields no usable details, send the original Burmese text with the basic SOS. Leave unknown details unset.

### Image SOS

1. The citizen captures or selects an image and can add a short Burmese description. If no image can be captured or selected, offer text or the basic SOS.
2. Classify visible hazard cues, such as apparent floodwater. Present suggestions as AI-derived. People counts, injuries, and other details that the image cannot establish reliably remain unknown unless the citizen reports them.
3. If classification fails or yields no usable result, send the basic SOS with any citizen description. Include the original image when it is available through the chosen transport and report access permits it.

### Sending before processing completes

- Save and send the basic SOS with its unique ID, request time, delivery status, and location when available. Include any content ready for that path. If no connection is available, save it as pending for transfer.
- The P1 online flow can include the original text, audio, or image when available. P0 direct and relay paths carry the basic One-Touch SOS and rescue updates. In P1, review payload limits for adding compact text details to those paths. [Full offline audio and image transfer](#p1-full-offline-media-transfer) remains P1.
- On the rescue screen, distinguish citizen input, AI-derived details, and fields that remain unknown. Show model confidence when available and flag uncertain output for review. If the original media did not transfer, indicate that it is unavailable on that device.
- Show whether processing is in progress, unavailable, or unsuccessful independently of SOS delivery and rescue progress. A model failure leaves an already saved SOS available under the same ID. Whether and how to share later AI results for that incident is open for review.

## P1 AI semantic compression

The proposed flow creates a compact report for transfers with limited payload space, including when richer reports use the [P0 relay path](#p0-multi-hop-relay). Compression is optional. It can shorten the report text, while the basic SOS remains ready to send through the P0 paths. The original report stays associated with the same SOS and is available to the team when transfer and access allow it.

### Details to preserve

| Area | What the compact report must retain |
| --- | --- |
| Incident and delivery identifiers | Keep `sos_id`, `message_version`, `created_at`, `input_type`, and `language` unchanged. Transport, routing, and authentication metadata stay outside the model's output. |
| Location | Keep the coordinates, GPS accuracy, township, and location source when available. Preserve reported addresses or landmarks that are needed to find the citizen, including the original Burmese wording when a paraphrase would be ambiguous. |
| Emergency and requested help | Preserve the reported hazard or situation, urgent changes, help requested, and access obstacles when present. For example, retain that people are trapped on a rooftop and need evacuation. |
| People and condition | Preserve reported counts, children or older people, injuries, and mobility needs. Keep distinctions such as **possibly injured**, **no injuries reported**, and **injury status unknown**. |
| Source and uncertainty | Keep each detail attached to its source, such as citizen text, machine transcript, image classification, or GPS. Preserve estimates, conflicting reports, missing values, and available model confidence. |

### Produce and validate the compact report

1. Start from the saved SOS, its structured fields, and the usable report text, transcript, or image description. Keep the required fields separate from the text the model can shorten.
2. Ask the model to condense repetition and secondary wording. Compare the result with the available source and protected fields. Reject it if a critical detail is missing, altered, unsupported by the source, or stated with greater certainty than reported. Check that the resulting payload fits the transfer limit.
3. Attach an accepted result as an **AI-compressed summary** if it is ready before the payload is queued for transfer. The rescue screen keeps verified message and delivery metadata separate from the summary and shows the original when available. Retain the same `sos_id`; a retry resends the queued payload. Sharing a later summary for an already sent SOS remains open for review.

### Fallback if compression fails

If the model is unavailable, runs too long, fails validation, or cannot fit the report within the payload limit, send the basic SOS through the available path. Include the original text, a usable transcript, or existing structured details when they fit. If the report content cannot fit, send the basic SOS first, retain the report for a suitable transfer, and show the receiving team which material is unavailable. With no eligible connection, keep the basic SOS pending. Compression does not change delivery or rescue status.

For review, use a report saying three people are trapped on a rooftop, including two children, one person may be injured, and evacuation is requested. A valid summary retains those counts, the rooftop location, the uncertainty about injury, and the evacuation request. A summary that reports a confirmed injury or omits the children uses the fallback.

## P1 advanced rescue prioritization

The proposed queue helps rescue teams decide which assigned SOS requests to review first. Teams retain dispatch and escalation decisions and follow their applicable response protocols. Township assignment, delivery receipts, and citizen-visible rescue status follow their existing flows.

### Suggest a review priority

1. Use a versioned set of rules approved by participating rescue teams. Start from the citizen's report, structured incident details, and any verified team observations. Consider the reported danger and whether it is worsening, people affected and their ability to reach safety, injuries or mobility needs, and the assistance requested. Show location accuracy, access obstacles, and resource needs separately so difficulty reaching a citizen does not lower reported urgency.
2. Keep the source of each factor visible. Treat AI-derived details as suggestions for the reviewer to check. Evaluate reported needs on the same basis regardless of input type, transport, GPS availability, or AI availability. If missing or conflicting details or low confidence prevent a suggestion, flag the incident for assessment.
3. Sort the active queue using the suggested priority or the team's current override. Proposed review order is **Immediate review**, **Priority review**, **Needs assessment**, then **Standard review**. Within a group, show the longest-waiting request first using its original creation time when reliable, or the first receipt time when it is unclear. Keep the **Needs assessment** group visible to reviewers. If ranking is unavailable, show the queue in wait order with a **Priority unavailable** label.

| Suggested group | Intended use |
| --- | --- |
| **Immediate review** | The report indicates immediate danger or rapidly worsening conditions. |
| **Priority review** | The report indicates time-sensitive assistance needs, with no immediate danger indicated by the available details. |
| **Needs assessment** | Available details are insufficient or too conflicting to suggest a priority. |
| **Standard review** | The available details support ordinary review under the team's approved rules. |

### Review, override, and reassess

1. Open an incident to see the suggested priority, the details that informed it, their sources, and any uncertainty. Compare with original text or media when available. Show the team-set priority alongside the suggestion when they differ.
2. An authorized member of the assigned rescue team can accept the suggestion, select a different priority, or flag the incident for assessment. Ask for a short reason when overriding. Save the `sos_id`, previous and new priority, original suggestion, rules version, reviewer, and time in the review history. [NIST guidance on review and override](https://airc.nist.gov/airmf-resources/playbook/manage/)
3. When new details arrive, refresh the suggestion and flag material changes for review. Keep any existing override active until an authorized team member changes it or returns the incident to suggested ranking. Where offline review is allowed, distinguish a pending local override from the last synced priority. If two overrides conflict at sync, surface the conflict for authorized review.

For the planning walkthrough, compare a report of people trapped by rising floodwater with a One-Touch SOS that has no GPS or description. The first gets an **Immediate review** suggestion under the draft rules. The second stays visible as **Needs assessment**. If a team member confirms immediate danger in the second case, they can raise it to **Immediate review** and record why.

## Delivery paths

| Path | SOS toward team | Status toward citizen |
| --- | --- | --- |
| Direct offline · P0 | Citizen device → nearby verified team device | Team device → originating citizen device over a direct connection |
| Multi-hop offline · P0 | Citizen device → intermediate devices → team device | Team device → intermediate devices → originating citizen device |
| Online · P1 | Citizen → server → assigned verified team | Team → server → citizen, with push notifications as a candidate alert |

Save pending SOS requests locally and retain their IDs across retries and transport changes. A server receipt, team-device receipt, and rescue acknowledgement each establish different events. A direct offline status update can reach the citizen when the two devices establish a connection. Showing verified rescue status requires a team update the app can authenticate.

## P0 direct offline communication

This flow uses the Flutter transport candidate for direct test-message exchange on Android. The Android APK is built. Exercise the protocol on two logical devices and two Android emulators, and confirm radios on physical Android phones as available. Mixed-platform and iOS direct exchange remain deferred.

### Discover and connect

1. The citizen app saves the SOS and adds it to the local outbox before looking for a nearby team. The rescue app makes the device discoverable when its team is available for nearby exchange. Plan to start with active, foreground screens on both devices. If nearby access is unavailable or permission is denied, retain queued messages and show what needs to be enabled.
2. Discovery exposes only connection metadata. The citizen app checks the team's identity after connection, before sharing the SOS. Use local test enrollment and the [township match](#p0-township-matching) in P0; formal credentials for newly formed teams follow in P1. A one-time team code or preloaded test key can pin the expected team identity. Location, SOS IDs, and report details stay inside the verified exchange.
3. During the first exchange, save an association with the originating citizen device for later status delivery. A team can return an update on the same connection. If they disconnect, the citizen can reopen the status screen to look for the team again. The devices check the saved peer association after reconnecting, so the team can return the update to the original guest device. The identity and offline verification mechanism remains open.

### Transfer and confirm delivery

| Message | Receiver action | Sender action after receipt |
| --- | --- | --- |
| SOS · citizen to team | Validate and save the SOS locally under `sos_id`, then send a receipt identifying that SOS. | Mark the SOS as delivered to the team device after receiving its matching receipt. |
| Rescue status update · team to citizen | Verify the team update, match it to the original `sos_id`, and save it under `update_id`. Return a receipt identifying both IDs. | Mark that update as delivered to the citizen device after receiving its matching receipt. |

A nearby connection or a completed send attempt still leaves delivery unconfirmed until the receiving app sends its receipt. The SOS receipt confirms that the team device saved the request. The citizen sees **Acknowledged** only after receiving the team's separate rescue status update. If the receiver cannot validate or save the message, it withholds the delivery receipt and the sender keeps the message pending.

### Retry after disconnecting

1. Keep each outgoing SOS or status update in the local outbox until its matching receipt is recorded. A disconnect can occur before delivery or after the receiver saves the message but before the receipt returns. On either device, reopen the pending exchange and resume discovery when nearby transfer is available again.
2. Once the eligible devices reconnect, retry only messages whose receipts are missing. Resend an SOS with the same `sos_id` and a status update with the same `sos_id` and `update_id`. Retry the whole pending message for P0.
3. If a retried message is already saved, the receiver sends the receipt again and keeps one incident or one update. A repeated older update does not replace the latest verified status on the citizen screen. New team status events each get their own `update_id`.
4. While waiting for reconnection, the citizen can still open the SOS and see its last verified update. The rescue team can see which updates are pending delivery. If internet becomes available and the online path is used, retain the same IDs for reconciliation.

For the contest demo, disconnect the devices after the team saves the SOS but before the citizen receives the receipt. On reconnect, verify that the team has one incident and the citizen sees delivery confirmed. Repeat with a team status update and its return receipt.

### Multi-device SOS intake

Target a star-shaped intake topology if the validated Flutter transport supports multiple independent sessions concurrently. Measure the concurrency and capacity of the Flutter BLE/LAN transport candidate on pilot phones. The rescue phone advertises as the hub, and each nearby citizen phone discovers it and opens its own direct connection. Keep the rescue phone available for new connections while it has capacity, even if a team member is reviewing another SOS. Authenticate each session before exchanging incident details.

| Situation | Proposed behavior |
| --- | --- |
| Several citizens send an SOS at once | Validate and save each request under its `sos_id` and authenticated originating device identity. Add each new incident to the rescue inbox and send its receipt on the connection that supplied it. A matching retry receives another receipt for the same incident. |
| The rescue phone reaches its connection or intake limit | Pause new connections or decline them until capacity returns. A citizen who has yet to receive a receipt sees **Pending**. Their device keeps the SOS locally and retries with the same ID after a short delay, staggered so multiple phones do not retry together. The rescue phone resumes accepting connections when capacity returns. |
| The team taps **Acknowledge SOS** | Save the update with its `update_id`, `sos_id`, and the incident's originating device identity. Send it only to that device on its active connection, then wait for its matching receipt. Other citizens' connections and queued updates continue independently. |
| The originating citizen has disconnected | Keep the update queued for that device. When it reconnects, verify the saved device association and send the same update on its new connection. Nearby endpoint IDs identify active connections. Persist the authenticated device identity to recognize a returning guest. |

The v0.4.0 hub reserves three session slots, including pending handshakes in both directions. Excess requests retry after a cooldown, and idle sessions release slots. Independent per-peer queues and persistent encrypted envelopes keep SOS and rescue updates associated with their original citizens across reconnects. The phone test will establish practical simultaneous BLE limits on pilot devices.

First run this on four Android emulators using the simulated transport and explicit in-range links. Then repeat on physical Android phones with internet off. Send three SOS requests close together and verify that the rescue inbox shows three distinct incidents. Acknowledge them in a different order and confirm each citizen receives only the update for their own SOS. Run the reconnect test with one citizen disconnected during acknowledgement. For the busy test, temporarily cap the hub at two connections and confirm that a waiting request resumes as capacity returns, with one saved incident and one copy of each update.

## P0 multi-hop relay

Multi-hop relay lets nearby phones carry messages between a citizen device and a rescue team that cannot connect directly. Each hop is a separate nearby connection and may happen at a different time. The [direct offline exchange](#p0-direct-offline-communication) stays in P0.

### Store, carry, and forward the SOS

1. The citizen app saves the SOS and offers it to a nearby phone with relay enabled. The relay saves the message and routing information in a persistent queue before sending a hop receipt. The citizen app then shows **Relayed**.
2. The relay carries the saved message while disconnected. When it encounters another eligible relay or an eligible verified rescue-team device, it forwards the message and waits for that device's hop receipt. Each relay records which peer passed it the SOS so it can help route a response back.
3. When a verified team device receives and saves the SOS, it opens the incident under the original `sos_id`. A relay's hop receipt confirms only that the next phone saved a copy. The citizen sees team delivery only if confirmation from the team reaches the originating device.

### Return rescue status to the citizen

1. The rescue team creates a status update with the original `sos_id` and a new `update_id`. Use a private return reference from the SOS to identify the originating device through the relay path. Intermediate phones handle routing information while the report contents and status details remain protected for the intended recipients.
2. Pass the saved update back toward the origin using the recorded previous hops. A relay saves the update before issuing its hop receipt. If the next phone is out of range, keep the update queued for a later encounter or use another known path for that return reference if one is available.
3. The originating device verifies the rescue team's update, matches it to the local SOS, and saves it by `update_id`. It then displays **Acknowledged**, **On the Way**, or **Rescued** as reported. While no verified response has arrived, it continues to show the last confirmed delivery and rescue progress.

### Retries, duplicate messages, and expiry

- If a connection drops before a hop receipt arrives, the sender retains the queued copy and retries it on a later contact using the same message identity. A relay that has already accepted that message returns another receipt without queuing a second copy.
- Keep enough forwarding history to avoid sending a message back around a loop. Preserve the SOS ID and each update ID end to end so later arrivals via relay, direct offline, or online delivery still resolve to one incident and one copy of each update.
- Use expiry, hop limits, and storage limits to bound how long and how far relays carry a message. If no path becomes available before forwarding stops, any recorded relay receipt still means only **Relayed**. The originating device retains the SOS for status checking and a possible direct or online retry.

**Example from concept image 4** — A sends an SOS to B, B later encounters C, and C later encounters the rescue team D. The team's acknowledgement travels D → C → B → A on later contacts. A shows **Relayed** after B saves the SOS and **Acknowledged** after the verified team update reaches A.

### Simulated Android virtual-device relay test

Use this plan on a Windows PC without needing a supply of phones. The deterministic simulated nearby transport exercises the real Dart SOS protocol, persistent queues, hop receipts and status lifecycle. Android Emulator 36.5 and later also supports a shared virtual Wi-Fi network, and modern emulator images support simulated Bluetooth on API 31+. On this PC the installed emulator is 37.3.10 with an API 37 image. The existing probe can first be tried over virtual local Wi-Fi, with virtual BLE as an optional transport experiment. [Interconnecting emulator instances](https://developer.android.com/studio/run/emulator-networking-interconnect) · [Emulator networking capabilities](https://developer.android.com/studio/run/emulator-networking)

The simulated transport replaces discovery and byte exchange only. The common application code still authenticates messages, persists them before receipts, retries them and verifies team updates. Every virtual device has its own stable test identity, trust state, independent queue and SQLite store. Record simulation, emulator plugin testing and physical radio testing as separate results.

#### PC test levels

| Level | Devices and transport | What to verify |
| --- | --- | --- |
| Dart simulation | Three or more independent logical nodes in one test process, with a controllable clock and link events | Relay logic, queues, restart from persisted storage, exact receipts, retry, expiry, duplicate suppression, and correct status progression. Run quickly without launching emulators. |
| Android emulator integration | Start with two AVDs, then three or four when memory permits | Screens, file persistence across app restarts, permissions UI, and the same application protocol using the simulated link adapter. Optionally try the real candidate over virtual Wi-Fi/BLE and record results separately. |
| Physical Android | Two phones when available, then three or four for relay or concurrent intake | Real discovery, permissions, range, radio interruptions, device compatibility, and actual rescue acknowledgement round trips. |

Use logical-node tests as the resource-light fallback if three or four AVDs cannot run simultaneously. They can exercise independent device state without requiring multiple Android processes. Keep the physical test tasks open until the required phones are available.

#### Host and emulator setup

1. On Windows, use Flutter 3.50 or newer, the Android SDK and Android Emulator. Create two AVDs first, then add `RelayB` or a third citizen as needed. Name the relay-test AVDs `CitizenA`, `RelayB`, and `RescueC`. Prefer the same API levels as pilot phones, with the installed API 37 image available as a starting point. Allocate RAM and disk according to PC capacity.
2. Install the same debug build on each AVD (`flutter install` with the device ID or `adb -s <emulator> install`). Confirm each has a stable test identity and a separate app store.
3. Treat public internet as unavailable for the SOS path. Disable mobile data and public internet access while keeping the local host link active for simulation. Do not use a backend or FCM. For virtual Wi-Fi experiments, leave the shared virtual Wi-Fi link enabled.
4. Route AVD simulated hops through a PC-only debug link:
   - Prefer a small local broker reached at the emulator host alias `10.0.2.2` where supported. It forwards opaque bytes only for currently allowed pairs, with no message persistence or rescue decision logic. A local connectivity matrix controls contact changes and fault injection.
   - The in-process Dart variant uses an in-memory link scheduler with the same topology and fault controls.
   - Start with only A–B allowed. Switch to B–C, then A–B again. Keep A–C disabled throughout.
   - Exclude the simulation controls from field builds.

Keep the simulated transport behind the same send, receipt, retry, and identity interfaces as the later `nearby` plugin. Testers should be able to copy connection diagnostics from each emulator, including current in-range peers and last hop result.

#### Two-emulator direct rehearsal

Before the three-device relay, run two AVDs as citizen and rescue with a simulated link enabled. Send a test SOS (or the current synthetic probe if SOS screens are not ready), confirm a matching receipt, then reverse direction. Disable the simulated link mid-transfer, re-enable it, and confirm the original IDs retry. A mismatched test passphrase or identity must not complete a verified exchange.

#### Three-device store-and-forward

1. Assign roles: guest citizen on A, opted-in relay on B, pre-enrolled test rescue on C. Keep A and C out of simulated range for the entire test. Only B is in range of one endpoint at a time.
2. Enable A–B only. Create a One-Touch SOS on A and record its `sos_id`. Confirm B persists the envelope before issuing a hop receipt, then confirm A shows **Relayed** and is still awaiting a rescue response. Disable A–B. Force-stop or reopen the relay app on B and confirm the SOS remains queued.
3. Enable B–C only. Confirm C opens one incident under the original `sos_id`. Acknowledge on C. Confirm B saves the signed team update for return, then disable B–C.
4. Enable A–B only. Confirm A displays **Acknowledged** only after it verifies the team update under the original `sos_id` and `update_id`. Capture those IDs and each emulator's delivery and rescue status.
5. Repeat with a simulated disconnect before a hop receipt, once outbound and once on the return acknowledgement. On reconnection, the sender retries the same message identity and each device still has one incident and one copy of the update.
6. Negative checks on the same three AVDs: leave A–C disabled and confirm they never complete a direct exchange; reject an unsigned or wrong-team acknowledgement; a second copy of the same `sos_id` does not create a second incident.

Record logical node or AVD names, API levels, simulated transport mode, and failure stage. In addition to disconnects, inject delayed and duplicate packets, a corrupted or wrong-team update, expired messages, and a looped forwarding attempt. Confirm verified status never regresses, hop limits are enforced, and originals remain queued when delivery is unconfirmed. If three emulators cannot run together, use three independent logical nodes for the full protocol scenario and use one or two emulators for UI and storage checks.

#### Four-device concurrent intake

When two- and three-device runs pass, simulate one rescue and three citizen devices, using four logical nodes or four AVDs when practical. Give the rescue hub a bounded simulated session limit. Send three SOS requests close together, acknowledge in a different order, and confirm each citizen receives only its own update. Cap the hub at two simulated links and confirm the waiting request resumes without duplicating incidents.

### Three-phone offline relay test

Run this on **physical Android phones** after the emulator simulation passes. It uses the real nearby radios, not the host-mediated link.

1. Use a guest citizen phone A, an opted-in relay phone B, and a pre-enrolled test rescue phone C. Turn off internet access on all three and keep the Nearby radios enabled. Keep A and C beyond direct range for the entire test. Move B so it connects to one endpoint at a time. iOS is not part of this Android milestone.
2. With B near A, send a One-Touch SOS and record its ID. Confirm A shows **Relayed** after B saves it. A should still be waiting for a rescue response. Disconnect B from A and reopen the relay app before approaching C to check that the SOS stayed queued.
3. Bring B near C. Confirm C receives one incident under the original SOS ID. Acknowledge it on C, check that B saves the team response for return, and disconnect B from C.
4. Return B to A. Confirm A displays **Acknowledged** only after verifying the team's update under the original SOS ID. Capture the SOS ID, update ID, and each device's status during the round trip.
5. Repeat with a disconnect before a hop receipt, once on the outbound SOS and once on the return acknowledgement. On reconnection, check that the sender retries the same message and that the recipient still has one incident and one copy of the update.

The [four-device concurrent intake test](#multi-device-sos-intake) checks concurrent direct intake. The three-device tests check delivery across separate encounters. Emulator simulation comes first; physical Android radios come second.

## P1 full offline media transfer

This proposed flow sends the original voice recording or image attached to an SOS to an authorized rescue team over a nearby connection. Send the basic SOS first and give rescue status messages priority over attachments. Show media progress separately so a team can review and acknowledge a delivered SOS while its media is still pending.

### Offer, send, and confirm the attachment

1. Save the original recording or image locally and queue it under an `attachment_id` linked to the existing `sos_id`. Prepare a transfer manifest with the attachment type, total byte length, integrity digest, and numbered part boundaries. Keep those identifiers and boundaries stable across retries of that file.
2. After establishing a [verified nearby connection](#p0-direct-offline-communication), offer the manifest to the receiving team device. It checks that the attachment belongs to an incident the team may access, that the media type is supported, and that it can accept the file within its limits. Its response identifies any parts already saved for this attachment.
3. Send the missing numbered parts. The receiver saves each part in protected temporary storage and records it before confirming progress. A repeated part for the same manifest can be acknowledged again using the saved copy. The citizen screen shows progress based on parts confirmed by the receiving device.
4. After all parts arrive, the receiving device checks the assembled file against the manifest, saves it under the incident, and sends a completion receipt for `sos_id` and `attachment_id`. The team can then play the recording or open the image. The citizen app shows the attachment as **Delivered** after receiving that receipt.

### Resume after a disconnect

| Situation | Proposed handling |
| --- | --- |
| The link drops with only part of the file saved | Keep the outgoing original and the receiver's saved parts. Show the media as **Paused**. After the same devices reconnect and verify access, the receiver reports its saved part numbers and the sender resumes with the missing ones. |
| The file was saved, but the completion receipt was lost | The sender offers the same attachment ID and manifest again. The receiver reissues the completion receipt using the saved file. |
| A part is damaged, or the assembled file fails validation | Request the affected parts again if they can be identified. If the receiver cannot identify them, clear the invalid partial copy and restart that attachment under the same manifest. Withhold the completion receipt until validation succeeds. |
| The source file is unavailable, storage is full, or the partial copy has expired | Show the attachment as unavailable or waiting for space, as applicable. If the original is still available and the receiver cleared its parts, restart the transfer when it can accept the file. Keep the SOS, any usable transcript or description, and rescue status available throughout. |

Track progress per receiving device. If another authorized team device takes over, it reports its own saved parts. For the planning walkthrough, send five of eight parts of a voice recording, disconnect both devices, and reconnect. The sender should send only parts six through eight, and the team should see one complete recording under the original SOS.

The baseline proposal covers direct device-to-device media transfer. Whether the [relay path](#p0-multi-hop-relay) will also carry protected attachments in P1 remains open, including storage and expiry limits.

## P0 township matching

These are proposed routing rules for review. The SOS can be saved before its township or team is known. Keep the reported township, the selected team, and delivery progress separate so a match never implies the team received or acknowledged the request.

### Online matching · P1

1. The server receives the SOS with its existing ID, any GPS coordinates and accuracy, and any township the citizen selected.
2. Use the server's township boundaries to resolve usable coordinates. When coordinates are missing or ambiguous, check the citizen's selected township against the server directory. Keep its source as citizen-reported.
3. Look up verified teams that cover the township. Prefer the assigned team if it is eligible to receive the SOS. Record the selected team and route the request to it. A server receipt can appear while the township or team is still unresolved.

### Offline matching

1. The app checks usable coordinates against preloaded township polygons in GeoJSON. If the point falls clearly inside one polygon, use that township ID. If GPS is missing or the match is ambiguous, offer the optional township picker using the local boundary dataset.
2. Use the cached directory to find teams covering the township when available. Treat last reported availability as a hint. If the directory is missing or has no suitable entry, check whether a nearby team presents a [valid credential covering the township](#verify-a-new-team-without-a-cached-directory). Keep the SOS pending while there is no eligible match.
3. Transfer the saved SOS directly when an eligible team's device is reachable and can be verified under the offline verification policy. Show delivery only after that device confirms it saved the SOS. If the SOS later syncs to the server, reuse its ID and reconcile any recorded receipt or acknowledgement before routing again.

The team directory records the team ID, organization, township coverage, resources, verification status, and last reported availability. Later matching can factor in current team position, physical access, and available equipment.

### Missing GPS or uncertain township

| Situation | Proposed behavior |
| --- | --- |
| GPS is missing, denied, or too imprecise to tell which township applies | Save the SOS immediately and offer an optional township picker on the incident screen. A citizen selection supports township routing and leaves the exact position unknown unless coordinates are available. |
| The citizen skips township selection, or no reliable match can be made | Keep the township and team unset. Online, the server can accept the SOS and hold it for matching. Offline, keep it queued on the device. Show that the location is still needed for township routing. |
| A usable location or selected township is added later | Save it to the same SOS and retry matching if the request is still unassigned. |

### Assigned rescue team unavailable

1. If availability records or a team response indicate the assigned team cannot take the request, look for another eligible verified team covering that township. If none can take it, consider a verified team in a neighboring township under the fallback policy.
2. Online, the server checks the registered directory and records the reassignment against the original SOS ID. Offline, the app considers reachable teams whose credentials establish eligibility under the fallback policy, using the cached directory as a source of candidates. A failed connection leaves delivery pending. How long to wait before trying another team is open.
3. If there is no eligible replacement, retain the SOS and show that no team is assigned or that delivery to the selected team is still pending, as applicable. Retry when connection or directory information changes. If a team has already acknowledged the SOS, the proposed rule is to require a coordinated handoff before assigning another team.

For the Maubin demo, an SOS inside the sample Maubin boundary first matches the verified team assigned there. A neighboring-township team is considered only after eligible local options are exhausted and the fallback policy allows it. The demo uses illustrative coverage and availability.

## P0 rescue team verification and basic security

This is a proposed approval and verification flow. Verification determines who can receive protected incident details and issue rescue updates. Citizens can still create a basic SOS without an account.

### P0 test trust and verified offline relay

Pre-enroll test rescue device public keys through an offline setup procedure or bundle sample trust data. Verify possession of the appropriate key before accepting a protected exchange. Sign team receipts and acknowledgements over the original message IDs and status so the originating citizen can verify them independently of the relay. A relay transports protected envelopes and cannot authorize team responses. Keep private keys in protected device storage and retain pending messages whenever verification fails. A successful test demonstrates offline communication using test identities; production approval and revocation follow in P1.

### Administrator website

P1 · Deferred until the offline prototype is validated.

The proposed private website gives authorized administrators a review queue, team records, and a list of each team's enrolled devices and credentials. The website uses the backend when connected. The Flutter app has the existing **Citizen** and **Rescue Team** roles. The backend checks the administrator's permission and scope for each review, issuance, or revocation action. [OWASP authorization guidance](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html#validate-the-permissions-on-every-request)

#### Review and approve a rescue team

1. A team submits its organization name, relevant township and requested coverage, and person-in-charge details. Its application appears as **Pending review** in the website queue.
2. An administrator opens the application and checks the organization, the proposed coverage, and the person-in-charge's authority to represent it. The administrator can request more information, approve the application with specific coverage, or reject it. Record who made the decision, when, and why.
3. Approval marks the team **Verified**, adds the approved coverage to the team directory, and enables Rescue Team access for authorized members. Device enrollment follows team approval and determines which phones can use that access offline.

#### Issue or renew an offline credential

1. An authorized team member signs in while online and enrolls the rescue phone. The phone generates its key pair and proves it controls the public key it submits. The private key stays on the phone.
2. The administrator reviews the device enrollment under the approved team and authorizes issuance. The backend checks that the team and member are active and that the requested permissions fit the approved coverage. It signs a time-limited credential with a unique ID that binds the device public key to the team, coverage, permissions, and validity period. The issuer's signing key stays with the backend.
3. The team phone receives and saves the credential for nearby exchanges. The website shows the device, credential ID, scope, expiry, and status. Renewal checks the same team and device eligibility before issuing a replacement. Repeating the same issuance request returns the existing result so the administrator can safely retry after a network interruption.

#### Suspend a team or revoke a credential

1. The administrator selects a single device credential, such as one for a lost phone, or suspends or revokes the whole team's access. The website shows the affected devices before confirmation and records the administrator, time, reason, and affected IDs.
2. The backend blocks the affected access online and publishes updated signed revocation data. Revoking one device leaves other eligible devices on the team active. Suspending or revoking the team affects its credentials and blocks further issuance while that access state applies.
3. An offline citizen phone applies revocations when it receives fresh trusted verification data. Until then, verification depends on the credential validity and the [offline freshness rules](#verify-rescue-updates-directly-offline). The website records when the server applied the decision and when the updated data was published. [IETF guidance on revocation freshness](https://datatracker.ietf.org/doc/html/rfc5280#section-8)

If temporary field approval is adopted, an administrator could grant a coordinator time-limited signing authority through the website. See the [local coordinator flow](#local-coordinator-offline-approval) for how that authority is used at the scene.

For the planning walkthrough, approve a team and enroll two phones. Verify that one phone can present its credential to an offline citizen. Revoke that phone's credential in the website and refresh the citizen app's verification data. Confirm that the revoked phone can no longer establish a verified exchange and the second phone can still do so.

### Verify rescue updates online · P1

1. An authenticated team member submits an update to the server for the existing `sos_id`. On every submission, the server checks active membership, current team verification, and whether that team is assigned to the incident or has an authorized handoff. Check incident access for reads as well as writes. [OWASP authorization guidance](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html#validate-the-permissions-on-every-request)
2. The server validates the requested status change and records the approved update with its `update_id` and authenticated team identity. If an identical update is resent, return the existing result. Reject a conflicting payload using the same update ID.
3. The citizen app loads verified status from the server through the originating device's access to that SOS. A push notification prompts the app to fetch the update. The SOS ID links the records, and guest status access requires a separate device-held proof scoped to the incident.

### Verify rescue updates directly offline

The following formal credential lifecycle is P1. P0 uses the locally enrolled test keys described above, including independent verification of relayed updates.

1. Bundle a baseline set of trusted issuer keys with the app and refresh verification data, including known revocations, when internet is available. Before sharing an SOS, the citizen app checks the team's credential and verifies that the nearby peer controls the corresponding key and is eligible to receive the incident. A cached directory entry helps matching and supplies team context.
2. The team device signs the status update, including the message version, `sos_id`, `update_id`, `team_id`, status, and update timestamp. The citizen device verifies the credential, its scope and validity, and the signature over those fields before applying the update. It also checks that the team is authorized for this SOS and that the update has yet to be applied. [NIST Digital Signature Standard](https://csrc.nist.gov/pubs/fips/186-5/final)
3. Reject updates with an invalid signature, a known revoked credential, or a team outside the incident's authorized scope. If the credential is missing or expired, or the trust data is too old, leave verification pending until it can be checked online. Keep the last verified rescue status and withhold a delivery receipt for the new update. An SOS still waiting for transfer remains available for another eligible device or for online delivery. An offline device relies on its last trusted revocation information until it refreshes. [IETF guidance on revocation freshness](https://datatracker.ietf.org/doc/html/rfc5280#section-8)
4. When internet returns, refresh verification data and reconcile offline updates with the server using the original IDs and proof. If the server finds an authorization conflict, flag it for review and use the server's confirmed status for the online view.

### Verify a new team without a cached directory

P1 · Formal credential enrollment and verification.

The proposed first-install package includes trusted issuer public keys and baseline township data. The team directory helps find candidates. An eligible team can establish its identity and coverage using a signed credential it brings to the nearby connection, even if the citizen has never downloaded the directory. [IETF certificate validation guidance](https://datatracker.ietf.org/doc/html/rfc5280#section-6)

| How the new team is approved | Proposed credential path |
| --- | --- |
| The team or approving authority can get online | Use the [administrator website](#administrator-website) to approve the team and authorize a short-lived credential. The rescuer saves it on the enrolled phone and can present it later to an offline citizen. |
| The team and citizen are offline | A pre-authorized [local coordinator](#local-coordinator-offline-approval) could issue a temporary team credential at the scene. The citizen app checks both the team's credential and the coordinator's delegation. |

1. The nearby team presents its credential and any delegation needed to trace it to an issuer the app trusts. The credential identifies the team, binds its device public key, and states its authorized coverage, permissions, and validity period.
2. The citizen app verifies the issuer and delegation, checks credential validity and the freshness of available trust data, and asks the nearby device to prove it holds the corresponding private key. The app compares the credential's coverage with the resolved or citizen-selected township. Share the SOS only after these checks pass. The unresolved-location policy still applies if the township is unknown.
3. Bind the SOS to the authorized team and verify subsequent updates against that incident. The SOS keeps its original ID for later server reconciliation. If the app cannot verify the team or its coverage, keep the request **Pending** and retry with an eligible team. A P0 relay can carry an eligible protected message under the relay policy.

For the planning walkthrough, start the citizen phone with the app's bundled trust and township data and an empty directory. With both phones offline, present a newly approved team's credential for the incident township, send an SOS, and verify the team's acknowledgement. Repeat with an expired credential, a credential from an unknown issuer, and a credential for a different township. In each of those cases, the request stays **Pending** and no verified acknowledgement appears.

### Local coordinator offline approval

P1 · This proposed flow gives an authorized coordinator a way to approve a newly formed rescue team when internet is unavailable. The coordinator uses a separate tool. The Flutter app keeps its Citizen and Rescue Team roles.

#### Authorize the coordinator before a disaster

1. An administrator uses the [administrator website](#administrator-website) to review the coordinator's identity, organization, and authority in the proposed area. The coordinator enrolls a device while online and proves it controls its signing key. The private key stays in protected storage on that device.
2. The backend signs a delegation that binds the coordinator and device public key to specific townships or a defined incident, permitted rescue credential actions, a validity window, and a maximum lifetime for temporary team credentials. The proposed delegation permits issuing team credentials within that scope. Issuer authority for additional coordinators stays with the backend.
3. The coordinator device saves the delegation and prepares for offline use by syncing the applicable approval policy and signed verification data. The citizen app can check the delegation against its bundled trusted issuer keys. [IETF certificate validation guidance](https://datatracker.ietf.org/doc/html/rfc5280#section-6)

#### Issue a temporary team credential offline

1. With all devices offline, the coordinator reviews the team name, person in charge, and requested coverage in person. The team phone creates an enrollment request with its public key and proves it holds the corresponding private key. The coordinator confirms the enrollment request on the intended phone before approving it.
2. The coordinator tool checks that its delegation is current and that the requested coverage and permissions fit its scope. It signs a temporary credential with a unique ID, the team ID, enrolled phone's public key, permitted coverage and actions, and expiry. The expiry stays within both the authorized lifetime and the coordinator delegation's own expiry. Save the decision and signed credential locally before handing it to the team phone. A retry of the same enrollment returns the same issuance record.
3. The team phone stores the signed credential and the coordinator's delegation and presents both to the citizen app. The citizen app checks the chain to a trusted issuer, scope, validity, and proof of device key ownership before sharing an SOS. If the coordinator cannot issue a valid credential or the citizen cannot verify it, the SOS stays **Pending** under the existing offline flow.

#### Reconcile approvals when internet returns

The coordinator tool syncs its issuance records for administrator review. The backend checks the delegation, approved scope, credential IDs, and any revocation or authorization conflicts. The administrator website shows the field approvals and their review state. An administrator can revoke affected credentials or the coordinator's delegation, and citizen phones apply those changes when they receive fresh verification data.

For the planning walkthrough, authorize a coordinator for sample Maubin coverage while online. Then take the coordinator, rescue, and citizen phones offline and use a citizen app with an empty team directory. Issue a temporary Maubin credential and verify the SOS round trip. Repeat with an expired delegation or a request outside Maubin to check that issuance is blocked and the SOS remains pending.

### Protect incident and verification data

- Use HTTPS for server traffic and an encrypted nearby exchange with verified peers for incident details. Keep device private keys and guest access proofs in protected device storage. [OWASP REST security guidance](https://cheatsheetseries.owasp.org/cheatsheets/REST_Security_Cheat_Sheet.html#https)
- Give authorized responding teams access to the coordinates and original reports needed for the incident. Restrict person-in-charge details to verification staff and keep incident details out of discovery broadcasts and push alerts.
- Record approval and revocation decisions, status submissions, and verification outcomes for review. Keep raw reports and access proofs out of those logs.

Review the flow with an approved team, a team with no assignment to the incident, a modified update, a repeated update, and an expired or revoked offline credential. Confirm that only a verified, authorized update changes citizen-visible rescue status.

## SOS delivery and rescue status lifecycle

These are proposed transition rules for review. **Delivery** records which device or service saved a message. **Rescue status** records what an authorized team reported about the incident. One SOS can have several transfer attempts and rescue updates under the same `sos_id`.

### Delivery transitions

| State or milestone | When it applies |
| --- | --- |
| **SOS Created** | The citizen app saves a new SOS locally and assigns its ID. |
| **Pending** | The SOS is queued or a transfer was attempted without a matching receipt. A timeout or disconnect keeps the attempt pending for retry under the same SOS ID. |
| **Relayed · P0** | An intermediate phone confirms that it saved the SOS for forwarding. |
| **Delivered to team device · P0** | A matching receipt from the intended rescue team confirms it saved the SOS. The receipt can return directly or through a relay. P1 adds server delivery. |
| **Received by server · P1** | The server confirms that it saved the SOS. The request can still be waiting for township matching, team assignment, or team delivery. |

After **SOS Created → Pending**, a matching relay or team-device receipt adds its corresponding milestone. A direct offline exchange can go from **Pending** straight to **Delivered to team device**. In P1, server and relay receipts can arrive in either order. Keep receipts by message, transport, and recipient. A later receipt or failed retry leaves stronger confirmation intact. If a new team takes over, track its delivery separately and keep the previous team's receipt in history.

A rescue update has its own delivery state under `update_id`. It starts pending, can be received by the server or relayed, and reaches **Delivered to citizen device** when the originating device confirms it saved the verified update. An acknowledgement from the rescue team is a rescue event, while the citizen device's receipt confirms transfer of that event.

### Rescue status transitions

| Current status | Next step in the team workflow | What the citizen sees |
| --- | --- | --- |
| **Awaiting team response** (`unconfirmed`) | **Acknowledged** | No verified rescue update has arrived yet. Delivery progress is shown separately. |
| **Acknowledged** | **On the Way** | The verified team has acknowledged the SOS. |
| **On the Way** | **Rescued** | The team reports that it is on its way. |
| **Rescued** | End of the planned rescue flow | The team reports that the operation is complete. |

The table shows the normal team workflow. A receiving device can move directly to a later stage when a valid update arrives ahead of earlier messages. For example, **On the Way** can appear before the device receives **Acknowledged**. Keep the earlier stage absent from history until its actual update arrives. Corrections, reopening a completed incident, and any intentional skips in the team workflow remain open for review.

### Late, duplicate, and out-of-order messages

| Arrival case | Proposed handling |
| --- | --- |
| A late update advances the incident | After checking the team and its authorization for this SOS, apply the later rescue stage even if an earlier stage has yet to arrive. Keep the team's reported event time and the device's receipt time distinct. |
| An earlier stage arrives after a later one | Record the verified event in history. Keep the current rescue status and avoid sending a second progress alert for the old stage. |
| The same update arrives twice, including over different transports | Match it using `sos_id` and `update_id`. If the update content matches, reuse the saved record and resend a direct or relay receipt when applicable. If the content conflicts under the same ID, keep the accepted record and flag the conflict. |
| Two distinct updates report the same stage | Keep the verified events in history. The citizen's status remains at that stage, with no repeated progress alert. |
| Authorization is unclear after a handoff | Hold the update for reconciliation and keep the last verified status attributed to the team that reported it. Apply a new team's update once its authority for that incident is established. |

Use the verified rescue stages and the incident's team assignment to decide what advances the display. Arrival order and a device's reported clock time alone do not determine which rescue status is current. For the P0 walkthrough, deliver **On the Way** directly offline, then deliver the earlier **Acknowledged** event through a relay and resend the same **On the Way** update. The citizen should still see **On the Way**, with one copy of each verified event in history.

## SOS and response data

Use a versioned message format shared by both roles and transports. The following fields are proposed for the contract.

| Area | Proposed fields and meaning |
| --- | --- |
| Identification | `message_version`, device-generated `sos_id`, `input_type`, `language`, and `created_at`. Use a full date and time, with UTC proposed. |
| Location | Coordinates, accuracy in meters, and township when known. |
| Emergency details | Disaster type, number of people, children and older people when reported, injuries, mobility, situation, and requested assistance. Unknown values remain explicit. |
| AI and provenance | `information_source` and `model_confidence` where available. Keep citizen input and AI-derived fields distinguishable. Link to original content when available. |
| Assignment and transport | `target_team_id` when resolved, `communication_mode`, and `delivery_status`. The same incident may travel over multiple transports. |
| Rescue updates | `update_id`, `sos_id`, `team_id`, `status`, `updated_at`, `message_version`, and authentication metadata. Use `sos_id` to apply the update to the original request and `update_id` to recognize repeat delivery of that update. |
| Authentication | Guest SOS creation remains available. See the [verification flow](#p0-rescue-team-verification-and-basic-security) for online authorization and offline signature checks. The proof format is open. |

See the [status lifecycle](#sos-delivery-and-rescue-status-lifecycle) for citizen-facing labels and transition rules.

### Sample JSON — One SOS ID across direct offline and online delivery

The examples use illustrative Maubin data for a One-Touch SOS and its acknowledgement. Each block groups the two messages for readability. The SOS and the update travel separately, with `communication_mode` identifying the transport. The authentication value is a placeholder. The team proof format remains open for review.

#### Online · P1

```json
{
  "communication_mode": "online",
  "sos_message": {
    "message_version": 1,
    "sos_id": "b5058330-2cf6-4c4a-9fbd-aacfe3d423ab",
    "input_type": "one_touch",
    "language": "my",
    "created_at": "2026-12-17T08:55:00Z",
    "location": {
      "latitude": 16.73,
      "longitude": 95.65,
      "accuracy_m": 15,
      "township": "Maubin"
    },
    "emergency_info": { "required_assistance": "help" },
    "information_source": {
      "location": "gps",
      "location.township": "township_boundary_match",
      "emergency_info": "one_touch_preset"
    },
    "model_confidence": null,
    "target_team_id": "RESCUE-MB-01",
    "delivery_status": "pending"
  },
  "rescue_status_update": {
    "message_version": 1,
    "update_id": "44c03d66-3718-4b8b-8ac7-685f6e771279",
    "sos_id": "b5058330-2cf6-4c4a-9fbd-aacfe3d423ab",
    "team_id": "RESCUE-MB-01",
    "status": "acknowledged",
    "updated_at": "2026-12-17T09:00:00Z",
    "authentication": "<team proof placeholder>"
  }
}
```

#### Direct offline · P0

```json
{
  "communication_mode": "direct_offline",
  "sos_message": {
    "message_version": 1,
    "sos_id": "b5058330-2cf6-4c4a-9fbd-aacfe3d423ab",
    "input_type": "one_touch",
    "language": "my",
    "created_at": "2026-12-17T08:55:00Z",
    "location": {
      "latitude": 16.73,
      "longitude": 95.65,
      "accuracy_m": 15,
      "township": "Maubin"
    },
    "emergency_info": { "required_assistance": "help" },
    "information_source": {
      "location": "gps",
      "location.township": "township_boundary_match",
      "emergency_info": "one_touch_preset"
    },
    "model_confidence": null,
    "target_team_id": "RESCUE-MB-01",
    "delivery_status": "pending"
  },
  "rescue_status_update": {
    "message_version": 1,
    "update_id": "44c03d66-3718-4b8b-8ac7-685f6e771279",
    "sos_id": "b5058330-2cf6-4c4a-9fbd-aacfe3d423ab",
    "team_id": "RESCUE-MB-01",
    "status": "acknowledged",
    "updated_at": "2026-12-17T09:00:00Z",
    "authentication": "<team proof placeholder>"
  }
}
```

`delivery_status: pending` shows the initial transfer state for the SOS. `status: acknowledged` records the team's later response. If the SOS or the same acknowledgement arrives over both paths, the receiving app uses the unchanged `sos_id` and `update_id` to keep one incident and one acknowledgement. A later **On the Way** update would use a new `update_id` and the same `sos_id`.

## P2 flood prediction

The proposed flood outlook gives rescue teams a way to review possible river flooding for a defined area and time window. Start with river reaches or catchments with usable observations and show township summaries where the model coverage supports them. Forecast review is a planning activity. SOS delivery, team assignment, and rescue updates continue through their existing flows.

### Data and forecast generation

| Candidate input | Use in the outlook |
| --- | --- |
| Observed and forecast rainfall | Use gauge observations or satellite rainfall estimates for recent rainfall and a weather forecast for expected rainfall. Keep observed and forecast values distinguishable. |
| River gauge observations | Use water level or discharge, upstream trends, observation times, and local thresholds where available. Myanmar's Department of Meteorology and Hydrology (DMH) is a candidate source for hydrological observations and flood bulletins. [DMH Hydrological Division](https://moezala.gov.mm/index.php/en/bay-bulletin/96) |
| Terrain and river network | Use elevation, catchment boundaries, and drainage to support river modeling and locate the modeled reaches on the map. Use township boundaries to summarize coverage for rescue teams. |
| Historical and recent flood observations | Use past gauge records and mapped flood extents to evaluate forecasts. Show recent observed flood extents and team field reports with their source, capture time, and coverage. |

1. Check each input's units, location, observation time, coverage, and freshness. Flag missing or stale stations before generating a forecast for the area.
2. Evaluate a river-flow model or an existing product such as GloFAS. For each supported reach and time window, estimate the chance of crossing a named river threshold. An ensemble can support a probability estimate, and local evaluation determines where that estimate is suitable to show. [GloFAS forecast glossary](https://confluence.ecmwf.int/spaces/CEMS/pages/315564094/7%2BGloFAS%2BGlossary)
3. Save each forecast run with its issue time, validity window, area, source versions, thresholds, and data quality notes. Use historical events held out from calibration to check missed events, false alarms, lead time, and whether probabilities match observed frequency before proposing operational use.

### Show risk and uncertainty

| Map or detail element | Proposed display |
| --- | --- |
| Flood outlook | Show a text label such as **Lower**, **Elevated**, or **High** beside the mapped reach and selected time window. Tie each band to a locally reviewed threshold and probability range. Show the measured or modeled quantity and the threshold in the detail view. |
| Forecast uncertainty | Where locally evaluated, show the estimated chance of crossing the named threshold. Explain limited confidence with concrete reasons such as sparse gauge coverage, stale inputs, or disagreement among forecast scenarios. |
| Coverage and freshness | Show the issue time, valid time, latest observation, and areas with limited coverage. Use labels and hatching for **Insufficient data**, **Out of coverage**, or **Expired**. A cached forecast displays its original issue time and becomes historical once its validity ends. |
| Observations and official warnings | Display observed flooding as a dated layer. Display any official warning in its own panel with issuer, area, and validity. Describe likely local impacts only where supported by exposure data, such as mapped settlements or infrastructure. [WMO impact-based forecast guidance](https://etrp.wmo.int/pluginfile.php/16270/mod_resource/content/0/wmo_1150_en.pdf#page=18) |

### Rescue team review

1. On the rescue map, select a river reach or township and forecast window. The detail view shows the forecast run, latest observations, uncertainty, changes from the previous run, and relevant official bulletins or field reports when available.
2. An authorized team member can mark the run **Reviewed** or **Needs follow-up** for that area and add a note about what was checked, such as a gauge reading that conflicts with the outlook. Review notes remain attached to the run, with reviewer and time recorded. The next run is available for a new review and can show the earlier note for context.
3. Use the reviewed outlook alongside official bulletins and field information for decisions such as monitoring a reach or preparing resources. Keep forecasts, observed conditions, and team notes attributable to their respective sources.

For a planning walkthrough, use an illustrative Maubin outlook with an **Elevated** label and a stale upstream gauge. The team sees the uncertainty reason, compares the available readings and bulletin, and marks the run **Needs follow-up**. When that forecast expires, the map shows **Expired** for the outlook.

## P2 intelligent rescue route planning

The proposed planner gives the assigned rescue team route options for an SOS. It uses the team's available resources and the conditions expected along the route. An authorized team member reviews the plan before using it for dispatch. Route selection stays separate from township assignment, SOS delivery, and citizen-visible rescue status.

### Inputs and route generation

| Input | How the planner uses it |
| --- | --- |
| Team start and incident destination | Use the team's reported position or staging point and the SOS location with its accuracy. If the destination is uncertain, ask the team to confirm an access or rendezvous point before proposing a route to the incident. |
| Road network, closures, and restrictions | Use mapped roads and bridges, direction and vehicle restrictions, and closure or reopening reports from road authorities and authorized field teams. Keep each report's affected segment, direction, source, time, and validity. [U.S. DOT roadway event data example](https://www.transportation.gov/av/data/wzdx) |
| Flood conditions | Use the [P2 flood outlook](#p2-flood-prediction) for forecast exposure during the expected travel window. Show observed flooding and official warnings alongside forecast risk, with their own sources and timestamps. |
| Team resources | Use confirmed availability of vehicles, boats, crew, equipment, and capacity for the reported needs. Check vehicle restrictions along road legs. Consider a boat or mixed-mode option only where approved waterways, access points, and handoff locations are mapped and the required team resources are available. |

1. **Filter for access and resources.** Exclude confirmed closed or flooded road segments from ground routes. Keep a reported closure blocked until an authorized source confirms reopening. A vehicle's capabilities and an improvement in the forecast leave the closure in place. [National Weather Service flood guidance](https://www.weather.gov/safety/flood-during)
2. **Compare the eligible routes.** Prefer lower forecast exposure and better-supported access over a shorter estimated travel time. Evaluate conditions at the estimated time the team would reach each segment. Use the ETA to compare otherwise similar options. Mark stale, missing, or conflicting access information as **Needs verification** and keep those options out of the recommended set until the team can verify them.
3. **Explain the result.** Show the suggested route and eligible alternatives with estimated travel time, required resources, critical crossings or transfer points, and the source and freshness of each significant restriction. If there is no eligible option, show **No verified route available** and identify what requires confirmation. The team can review a different staging point or a different available transport mode.

### Team review, override, and rerouting

1. An authorized member opens the plan from the assigned SOS and checks the destination, vehicle and crew availability, and conditions on the proposed path. The team can accept the suggestion, choose an eligible alternative, or propose different waypoints or resources.
2. Recheck an edited route against the same closure, flood, and resource constraints. A manual choice can change the order of eligible options. A blocked segment stays excluded until its status is verified. Record the selected route, the reason for any override, the reviewer, the time, and the data versions used under the same SOS ID.
3. If a closure, field report, forecast, or resource change affects the plan, flag it for review and offer a recalculated option. The team confirms the replacement. Offline, show the cached plan with its last check time and mark stale segments for verification. A saved plan can remain visible for reference when there is too little current information to recommend it.

For an illustrative Maubin walkthrough, the shortest ambulance route crosses a bridge reported closed. The planner excludes that bridge and shows a longer eligible route. If a new report puts access on the alternative in doubt, the team sees what needs verification and can review a different staging point or a resource-compatible route.

## Candidate stack

| Area | Candidate |
| --- | --- |
| Mobile app and local storage | Flutter, Dart, sqflite / SQLite |
| Localization and location | Flutter ARB/gen-l10n, Geolocator candidate |
| Backend and geospatial storage | Python, FastAPI, PostgreSQL with PostGIS |
| Offline transfer | Simulated nearby transport on Android emulators for protocol tests; Flutter `nearby` 0.2.2 BLE/local Wi-Fi experiment on physical Android, pending radio validation |
| Online alerts · P1 | Firebase Cloud Messaging |
| Offline maps and township boundaries | MapLibre and GeoJSON |
| Speech, language, and image processing · P1 | Other team's Burmese speech-to-text component, lightweight custom Burmese NLP, and MobileNet / LiteRT |
| Model training | Python and PyTorch |

## Open decisions

- Confirm launch coverage, boundary and team-directory sources, and cache refresh and expiry rules. Review the optional township picker, GPS accuracy and boundary ambiguity rules, and how to handle an SOS that remains unassigned after the server receives it.
- Define the order among eligible teams in the same or neighboring townships, how long to wait before treating a team as unreachable, and how to coordinate handoffs after acknowledgement.
- Confirm the administrator website's access scopes, who may approve or revoke credentials, what evidence is needed for approval, and the credential format, lifetime, refresh window, and offline handoff rules.
- Confirm the first-install trust data, who may act as a local coordinator, the device tool and in-person checks they use, delegation and temporary credential limits, and how administrators resolve conflicts after reconnection.
- Define how a guest device proves its identity when it reconnects, the permission prompts and background discovery behavior, receipt format, and retry timing. Review how to represent status corrections, incident reopening, and conflicting team updates during a handoff.
- Measure simultaneous direct connections first on Android emulators with the simulated transport, then on pilot Android phones, and choose intake limits, retry delays, and when to release idle connections.
- For P0 relay, define how phones opt in, how protected messages and return references work offline, which paths are eligible, and what expiry, hop, and storage limits apply. Confirm the emulator in-range control and host-broker approach used for the simulated Android virtual-device test.
- Define which AI processing must run offline, direct offline limits for report text and transcripts, and whether later AI results should sync to an already delivered SOS. Agree on how to assess Burmese transcription, text extraction, and image classification on target devices.
- Confirm the first-launch language choice, Burmese emergency glossary, township display names, and whether pilot devices need a bundled Myanmar font or legacy text support.
- For P1 compression, agree on payload limits, the time budget, and how to evaluate whether Burmese summaries preserve critical facts and uncertainty.
- For P1 prioritization, agree with rescue teams on review groups, qualifying signals, wait-time handling, override permissions, and how to evaluate the ordering with sample incidents before operational use.
- For P1 media transfer, define supported formats, file and part size limits, partial-file retention, and whether relay phones can carry protected attachments.
- For P2 flood prediction, confirm data access, pilot rivers or catchments, supported forecast windows, local thresholds, uncertainty labels, and who reviews forecast quality and field discrepancies.
- For P2 route planning, confirm local closure and reopening sources, supported transport networks, resource reporting, freshness limits, and which team members can approve or change a route.
- Decide who can access location and original reports and how long each device and service retains them.
