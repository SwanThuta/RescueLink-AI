# RescueLink AI agent instructions

## Current authorization

Development is authorized for the real Flutter Android app. Prioritize offline store-and-forward SOS, Burmese-first usability, cached GPS and power-conscious discovery. Team members own physical test execution. Gateway upload belongs to the later server milestone. Defer iOS builds, Sideloadly installation, and mixed-platform radio work.

Work in this order:

1. Keep the existing two-device Android transport prototype usable.
2. Implement and run the [simulated Android virtual-device relay test](design.md#simulated-android-virtual-device-relay-test) with independent logical nodes in Dart, then use multiple Android emulators when the PC has enough resources. Exercise queues, hop receipts, status progression, retries, and duplicate IDs.
3. Validate the chosen nearby plugin whenever two physical Android phones are available. Run three- and four-phone physical pilot tests when enough devices are available, without delaying simulator-based development.
4. Resume iOS and mixed-platform radio tests in a later milestone.

## Sources and scope

- Use [spec.md](spec.md) for confirmed requirements and P0 acceptance scenarios. Use [design.md](design.md) for proposed implementation choices and open decisions. [readme.md](readme.md) is the project and demo overview.
- Preserve the approved milestone boundary. Flutter/Dart in `mobile/` is the app framework. **Android is the active platform.** P0 on Android is direct offline and multi-hop SOS and acknowledgement relay, with basic offline test trust, localization, GPS, and persistent local queues. Use a simulated nearby transport on independent Dart nodes and Android Virtual Devices to test relay logic. Validate the interoperable Flutter transport plugin on physical Android phones before treating radio behavior as proven. Use existing plugins for platform communication.
- Defer iOS device testing, administrator website, production team accounts and credential administration, local coordinator tool, backend, and online SOS communication. P0 relay testing must work with locally enrolled test identities and no internet service.
- Teammates own GPS and township boundary/geospatial work as well as the Burmese speech-to-text model. RescueLink owns integration of their components, including the P1 speech input contract, recording and SOS delivery, and handles unavailable or failed components without blocking basic emergency messages.
- Preserve guest emergency SOS, SOS creation when GPS is unavailable, and the AI-independent basic SOS. Track citizen delivery progress and verified team rescue progress separately.
- Treat the four concept images as design references. Use illustrative township boundaries, teams, incidents, and locations for examples. Keep official contest rules and judging criteria pending until organizer materials are available.

## Updating the context

- Record approved scope changes in the specification and update related design and demo text in the same change.
- Mark proposed technology, data fields, and unresolved policies as such. Keep them open until they are confirmed.
- Preserve the Burmese-first interface direction and flag production wording that needs review.
- Keep Android-first sequencing explicit. Do not treat emulator simulation as a substitute for later physical Android radio tests, and do not expand into iOS work unless the user reopens that milestone.
- Check Markdown links and the consistency of priorities, examples, and demo steps before handing back changes.
