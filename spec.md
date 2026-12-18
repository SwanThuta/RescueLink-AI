# RescueLink AI specification

**Project stage** — Current development focuses on the Flutter app for **Android**, built and tested on Windows. iOS is deferred. The next engineering milestone is simulated multi-hop relay on the PC, with physical Android radio validation when phones are available. This revision covers planning only.

## Goal and users

Enable people in Myanmar to request disaster assistance and receive rescue updates when internet access is disrupted. One Flutter app serves both roles. **Build and validate Android first**; keep a shared Dart codebase so iOS can follow without a second protocol.

| Role | Capabilities | Access |
| --- | --- | --- |
| Citizen | Create an SOS, share location when available, and check rescue status. An opted-in phone can relay another citizen's SOS and the rescue team's response in P0. | Emergency SOS creation works without login. |
| Rescue Team | Receive an SOS, view its location, and acknowledge or update the incident. P1 adds AI details and original reports. | P0 tests use pre-enrolled trusted test team devices. Formal organization review, accounts, and credential administration follow in P1. |

## SOS inputs

| Input | Priority | Behavior |
| --- | --- | --- |
| One-Touch | P0 | Create a preset help request and include GPS coordinates when available. This flow works without AI. |
| Burmese text | P1 | Accept text and extract emergency information from it. |
| Burmese voice | P1 | Accept a recording and integrate Burmese speech-to-text developed by the other team. Extract emergency information from its transcript when available. |
| Image | P1 | Accept an image and classify visible hazard cues. |

Every SOS has a unique ID, creation timestamp, and delivery status. Include coordinates and accuracy when GPS is available, and township when resolved. If AI is unavailable or fails, the citizen can still send a basic SOS. Routing when the location is unknown is an open decision.

## Routing and response

- In P0, match a located SOS offline using township boundaries and the cached team directory. In the illustrative Maubin case, the initial match is a verified team assigned to Maubin. Add server-side matching in P1.
- When the assigned team is unavailable or unreachable, an available team in a neighboring township can receive the SOS. The fallback trigger and selection rules are open.
- Support direct offline and multi-hop delivery of SOS requests and rescue updates in P0. Add online delivery and status updates through the server in P1.
- Show delivery and rescue progress separately. A relay receipt means an intermediate phone saved the message for forwarding. **Acknowledged** requires a verified rescue team update tied to the original SOS ID.

## Priorities

| Priority | Feature | Planned scope |
| --- | --- | --- |
| P0 · Essential | Citizen and Rescue Team app | One Flutter Android app with both roles, guest emergency SOS and pre-enrolled test rescue identities. iOS is a later platform milestone. |
| P0 · Essential | One-Touch SOS | Create a preset help request without AI and include GPS when available. |
| P0 · Essential | Burmese and English interface | Provide both languages for One-Touch SOS and offline status. |
| P0 · Essential | GPS location | Attach coordinates and accuracy when available. Keep basic SOS creation available when GPS is unavailable. |
| P0 · Essential | Cached offline GPS | Keep the last permitted GPS fix, accuracy and capture time. Attach it without waiting for a new satellite fix and show when it is stale. |
| P0 · Essential | Power-conscious relay discovery | Default to Android's filtered low-power BLE scan mode so the hardware controls scan duty cycling even when locked. Avoid persistent CPU and Wi-Fi wake locks, release idle connections, and measure endurance on physical Android devices. |
| P0 · Essential | Background and screen-off relay | Run a user-enabled Android connected-device foreground service with its own relay engine and persistent queue. Show a notification with a stop action, recover failed radio discovery, and preserve pending messages if Android stops the service. |
| P0 · Essential | Offline township matching | Resolve GPS coordinates using preloaded GeoJSON and look up the verified team in the cached directory. |
| P0 · Essential | Direct offline SOS transfer | Discover nearby Android phones and exchange messages without internet. Support multiple direct citizen connections where the validated transport permits. Confirm the same protocol later on iOS. |
| P0 · Essential | Multi-hop relay | Store, carry, and forward One-Touch SOS requests, team delivery receipts, and verified rescue updates through intermediate phones. |
| P0 · Essential | Two-way offline rescue status | Return verified team updates to the originating citizen under the same SOS ID, directly or through relays. |
| P0 · Essential | Concurrent SOS intake | Reserve bounded nearby connection slots; accept several independent SOS requests and keep each incident's status and encrypted return updates associated with the originating citizen. |
| P0 · Essential | Basic offline security | Use pre-enrolled test team keys, authenticate each exchange and team update, and protect citizen location and relayed content. No server or administrator website dependency for the P0 test. |
| P1 · Important | Administrator, server and credential administration | Organization approval, team accounts, issuance, renewal, revocation, and local coordinator workflow. |
| P1 · Important | Online SOS communication | Match incidents on the server, deliver SOS requests to verified teams, and return status updates to citizens. |
| P1 · Important | Gateway upload | Any participating phone with internet can submit an authorized encrypted SOS to the central rescue map under its original ID. Persist upload retries and continue offline relay. |
| P1 · Important | Burmese Text SOS | Accept Burmese text and extract emergency details. |
| P1 · Important | Burmese Voice SOS | Integrate the other team's Burmese speech-to-text component and extract emergency details from the transcript. |
| P1 · Important | Image SOS | Accept an image and classify visible hazard cues. |
| P1 · Important | AI semantic compression | Condense report content for transfer while preserving essential rescue details and their uncertainty. |
| P1 · Important | Advanced rescue prioritization | Help rescue teams identify which incidents to review first using available incident details. |
| P1 · Important | Full offline media transfer | Exchange original audio recordings and images over offline connections. |
| P2 · Future | Flood prediction | Explore forecasting flood risk using suitable data sources. |
| P2 · Future | Intelligent rescue route planning | Explore route suggestions that account for access conditions and rescue resources. |

## Proposed technology stack

| Component | Technology | Role |
| --- | --- | --- |
| Mobile app | Flutter and Dart | Shared Citizen and Rescue Team experiences. **Android is the current development and test target**; iOS uses the same codebase later. |
| Localization | Flutter gen-l10n and ARB resources | Burmese-first UI, English fallback, and language-specific text styles |
| On-device database | sqflite with SQLite | Persist SOS requests, status updates, outgoing messages, and routing data for offline use |
| Location | Geolocator candidate | Capture optional coordinates and accuracy |
| Backend | Python and FastAPI | Online SOS intake, team access, routing, and status updates |
| Server database | PostgreSQL with PostGIS | Incident and team records, township boundaries, and online geospatial matching |
| Online notifications | Firebase Cloud Messaging | Alert devices to new incidents or status updates recorded by the backend |
| Offline transfer | Flutter `nearby` 0.2.2 candidate and a PC simulated transport | Test store-and-forward with independent virtual devices in Dart and Android Virtual Devices. Validate real BLE/local Wi-Fi using available physical Android phones. |
| Maps and boundary data | MapLibre and GeoJSON | Display locations and distribute versioned township boundaries for offline matching |
| Burmese voice and text | Other team's speech-to-text component and lightweight Burmese NLP candidate | Agree on the speech-to-text interface and integrate its output in P1 |
| Image classification | MobileNet with LiteRT | Identify visible hazard cues |
| Model training | Python and PyTorch | Train and evaluate models using suitable Burmese and hazard datasets |

Flutter is the application framework. Develop Android on Windows. Validate relay protocol, queues and status using simulated virtual devices; exercise the real app with Android emulators as PC capacity allows. Test the radio plugin whenever two physical Android phones are available. Physical three-phone relay and multi-device intake tests remain pilot acceptance scenarios and do not block protocol development. The basic SOS flow works independently of internet and model availability.

## Proposed database design

### Server records · P1

| Record | Key and relationships | Contents |
| --- | --- | --- |
| `townships` | `township_id` | Name, versioned PostGIS boundary, and source. The corresponding GeoJSON snapshot uses the same township IDs. |
| `rescue_teams` | `team_id` | Organization, verification state, resources, and last reported availability with its timestamp. |
| `team_members` and `team_verification_reviews` | Member and review IDs linked to `team_id` | Team account membership, person-in-charge details, review outcome, and review timestamp. Restrict access to verification details. |
| `team_coverage` | `team_id` and `township_id` | Which townships a team covers. An SOS can be assigned to a verified team from this directory. |
| `sos_incidents` | Device-generated `sos_id` | Input type, language, creation time, optional GPS point and accuracy, optional township, reported emergency details, and message version. Guest creation requires no citizen account record. |
| `sos_reports` | `report_id` linked to `sos_id` | Original report text or references to available media, extracted details, information source, and model confidence when available. Originals and AI-derived details can be identified separately. |
| `sos_assignments` | `assignment_id` linked to `sos_id` and `team_id` | Routing outcome, assignment time, and reassignment history when another team takes over. |
| `rescue_status_updates` | `update_id` linked to `sos_id` and `team_id` | Verified team status, reported time, message version, and authentication metadata. |
| `delivery_events` | `delivery_event_id` linked to `sos_id` and to `update_id` when the event concerns a status update | Transport, receipt or transfer outcome, and event time. Delivery events and rescue status updates have separate histories. |

Enforce unique SOS and update IDs so arrival over more than one path can resolve to the same record. Index township geometry for boundary queries, team coverage by township, and incident activity by SOS ID. Keep optional locations and team assignments unset until they are available.

### On-device records

| Record | P0 use |
| --- | --- |
| Local SOS and rescue updates | Store SOS records and verified status updates by their shared identifiers. Let the originating guest device reopen its SOS and the rescue team inspect received cases offline. |
| Outbox and delivery records | Persist an outgoing SOS or status update before transfer. Store the message identity, transport outcome, and latest attempt so pending sends can resume and repeated receipt can be recognized. |
| Township snapshot and rescue-team directory | Store versioned GeoJSON and cached team coverage, verification information, and last reported availability for offline matching. |
| Relay queue and forwarding history | Persist protected SOS requests, team receipts, and rescue updates with their routing references, expiry, and hop receipts. Resume transfers after a disconnect or restart. |
| Test trust and device identity | Persist stable device identity, locally enrolled test team public keys and scope, and protected key references. Formal credential management is P1. |

Write outgoing SOS or status changes together with their outbox entries so a restart does not lose a pending transfer. Record verified status events independently and advance the current rescue stage monotonically. In P1, add local metadata for captured text and media and references to any files available on the device. Guest access across devices, production offline verification, and retention periods remain open for review.

## P0 acceptance scenarios

1. A guest creates a One-Touch SOS with AI unavailable. With no reachable connection, it is saved and shown as pending. With no GPS, the guest can still create a basic SOS.
2. With internet disabled, the sample Maubin coordinates resolve to a verified Maubin team. Once the fallback policy is approved, test the neighboring-township path separately.
3. With internet disabled on both devices, the citizen sends a direct SOS to a nearby verified team device and receives a direct rescue status update under the same SOS ID.
4. In the [simulated Android virtual-device relay test](design.md#simulated-android-virtual-device-relay-test), run three independent logical devices on the PC. Start with Dart tests, then use three Android emulators when practical. Keep the citizen and rescue virtual devices out of simulated range. The intermediate device stores and carries the SOS, then carries the team's verified acknowledgement back under the original SOS ID. The citizen sees **Relayed** after the relay saves the SOS and **Acknowledged** only after the team's response arrives. Repeat on physical phones when three are available using the [three-phone offline relay test](design.md#three-phone-offline-relay-test).
5. Retries across a disconnect and duplicate arrivals by direct or relay paths leave one incident per SOS ID and one update per update ID. An unauthorized device cannot issue a status update that the citizen app treats as verified. Send Acknowledged, On the Way and Rescued over independent paths; a later stage arriving before earlier updates remains current after those earlier updates arrive.
6. Repeat the direct exchange on two Android emulators and two physical Android phones when available. Simulate three-device relay and four-device concurrent intake before later physical tests. Record logical device or AVD names, API or OS versions, simulated or real-radio transport, failure stage and outcomes. Keep simulated and physical test results distinct. These P0 tests use local test trust and no server. iOS pairings are deferred.

## P1 acceptance scenarios

1. A citizen sends an SOS through the server and receives a verified team's update under the same SOS ID. The same request arriving offline keeps one incident.
2. Burmese text, Burmese voice, and an image can each create an SOS. The team can distinguish citizen-reported information, AI-derived details, and unknown fields. A basic SOS remains available if AI fails.
3. Test organization approval, credential issuance and revocation, and local coordinator approval when the P1 administrator and backend work is available.

See [design.md](design.md) for proposed flows and open design decisions.
