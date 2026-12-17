# RescueLink AI specification

**Project stage** — The One-Touch SOS demo is the first development slice. The full priorities below describe planned scope.

## Goal and users

Enable people in Myanmar to request disaster assistance and receive rescue updates when internet access is disrupted. One Android app serves both roles.

| Role | Capabilities | Access |
| --- | --- | --- |
| Citizen | Create an SOS, share location when available, and check rescue status. Citizen forwarding through intermediate phones is P1. | Emergency SOS creation works without login. |
| Rescue Team | Receive an SOS, view its location, inspect AI-derived details and available original reports, and acknowledge or update the incident. | A team account is verified after review of its organization name, relevant township, and person-in-charge details. |

## SOS inputs

| Input | P0 behavior |
| --- | --- |
| One-Touch | Create a preset help request and include GPS coordinates when available. This flow works without AI. |
| Burmese text | Accept text and extract emergency information from it. |
| Burmese voice | Accept a recording, transcribe Burmese speech, and extract emergency information. |
| Image | Accept an image and classify visible hazard cues. |

Every SOS has a unique ID, creation timestamp, and delivery status. Include coordinates and accuracy when GPS is available, and township when resolved. If AI is unavailable or fails, the citizen can still send a basic SOS. Routing when the location is unknown is an open decision.

## Routing and response

- Use township boundaries and the registered team directory to match a located SOS to a verified team covering that township, online or offline. In the illustrative Maubin case, the initial match is a team assigned to Maubin.
- When the assigned team is unavailable or unreachable, an available team in a neighboring township can receive the SOS. The fallback trigger and selection rules are open.
- Support online SOS delivery and status updates through the server. Support direct offline SOS delivery and status updates between a citizen device and a rescue-team device in P0.
- Show the citizen delivery progress and rescue progress. Each team response refers to the original SOS ID. The P1 relay receipt indicates that an intermediate device accepted the message for forwarding.

## Priorities

| Priority | Feature | Planned scope |
| --- | --- | --- |
| P0 · Essential | Citizen and Rescue Team app | One Android app with both roles, guest emergency SOS for citizens, and reviewed accounts for rescue teams. |
| P0 · Essential | One-Touch SOS | Create a preset help request without AI and include GPS when available. |
| P0 · Essential | Burmese Text SOS | Accept Burmese text and extract emergency details. |
| P0 · Essential | Burmese Voice SOS | Transcribe Burmese speech and extract emergency details from the transcript. |
| P0 · Essential | Image SOS | Accept an image and classify visible hazard cues. |
| P0 · Essential | GPS location | Attach coordinates and accuracy when available. Keep basic SOS creation available when GPS is unavailable. |
| P0 · Essential | Offline township matching | Resolve GPS coordinates using preloaded GeoJSON and look up the verified team in the cached directory. |
| P0 · Essential | Online SOS communication | Send the SOS through the server to the assigned rescue team. |
| P0 · Essential | Direct offline SOS transfer | Send the SOS directly from the citizen device to a nearby rescue-team device without internet. |
| P0 · Essential | Two-way rescue status | Return verified team updates to the originating citizen under the same SOS ID, through the server online or directly between the two devices offline. |
| P0 · Essential | Basic security | Verify rescue-team accounts, restrict who can post team updates, and protect citizen location and report data. |
| P1 · Important | Multi-hop relay | Store, carry, and forward SOS messages and rescue updates through intermediate devices. |
| P1 · Important | AI semantic compression | Condense report content for transfer while preserving essential rescue details and their uncertainty. |
| P1 · Important | Advanced rescue prioritization | Help rescue teams identify which incidents to review first using available incident details. |
| P1 · Important | Full offline media transfer | Exchange original audio recordings and images over offline connections. |
| P2 · Future | Flood prediction | Explore forecasting flood risk using suitable data sources. |
| P2 · Future | Intelligent rescue route planning | Explore route suggestions that account for access conditions and rescue resources. |

## Proposed technology stack

| Component | Technology | Role |
| --- | --- | --- |
| Android app | Kotlin and Android Studio | Citizen and Rescue Team experiences in one app |
| On-device database | Room with SQLite | Persist SOS requests, status updates, outgoing messages, and routing data for offline use |
| Backend | Python and FastAPI | Online SOS intake, team access, routing, and status updates |
| Server database | PostgreSQL with PostGIS | Incident and team records, township boundaries, and online geospatial matching |
| Online notifications | Firebase Cloud Messaging | Alert devices to new incidents or status updates recorded by the backend |
| Direct offline transfer | Nearby Connections API | Exchange SOS and status messages between nearby citizen and rescue-team devices in P0 |
| Maps and boundary data | MapLibre and GeoJSON | Display locations and distribute versioned township boundaries for offline matching |
| Burmese voice and text | whisper.cpp and a lightweight custom Burmese NLP model | Transcribe voice and extract emergency details from speech transcripts or text |
| Image classification | MobileNet with LiteRT | Identify visible hazard cues |
| Model training | Python and PyTorch | Train and evaluate models using suitable Burmese and hazard datasets |

These are candidates from the project brief. Model quality and supported Android devices are open for validation. The basic SOS flow works independently of model availability.

## Proposed database design

### Server records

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
| Report metadata and local media references | Keep references to captured reports where available. Full offline media transfer remains P1. |

Write outgoing SOS or status changes together with their outbox entries so a restart does not lose a pending transfer. P0 needs only the direct citizen-to-team path and direct status return. Multi-hop forwarding adds intermediate-device storage and is P1. Guest access across devices, offline verification, update ordering, and retention periods remain open for review.

## P0 acceptance scenarios

1. A guest creates a One-Touch SOS with AI unavailable. With no reachable connection, it is saved and shown as pending. With no GPS, the guest can still create a basic SOS.
2. Burmese text, Burmese voice, and an image can each create an SOS. The team can distinguish citizen-reported information, AI-derived details, and unknown fields.
3. The same test coordinates resolve to the same township online and offline using equivalent boundary data. The sample Maubin request matches a verified Maubin team. Once the fallback policy is approved, test the neighboring-township path separately.
4. A citizen sends an SOS through the server and receives a verified team's update under the same SOS ID.
5. With internet disabled on both devices, the citizen sends a direct SOS to a nearby verified team device and receives a direct rescue status update under the same SOS ID.
6. Retrying an SOS or receiving it through both P0 paths leaves one incident. An unauthorized device cannot issue a status update that the citizen app treats as verified.

See [design.md](design.md) for proposed flows and open design decisions.
