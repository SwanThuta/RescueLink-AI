# RescueLink AI agent instructions

## Current authorization

The Flutter transport prototype is authorized in the `codex/flutter-offline-relay` branch based on `main`. First establish direct offline message and receipt exchange between Android and iOS phones. Multi-hop implementation follows physical-device validation of this first milestone. The Kotlin `0.3-demo` remains the reference on its existing branch.

## Sources and scope

- Use [spec.md](spec.md) for confirmed requirements and P0 acceptance scenarios. Use [design.md](design.md) for proposed implementation choices and open decisions. [readme.md](readme.md) is the project and demo overview.
- Preserve the approved milestone boundary. Flutter/Dart for Android and iOS is the planned app framework. P0 is direct offline and multi-hop SOS and acknowledgement relay, with basic offline test trust, localization, GPS, and persistent local queues. Validate an existing interoperable Flutter transport plugin on physical phones before migrating the full app. Custom native integration is outside the current plan.
- Defer administrator website, production team accounts and credential administration, local coordinator tool, backend, and online SOS communication to P1. P0 relay testing must work with locally enrolled test identities and no internet service.
- The other team owns Burmese speech-to-text development. RescueLink owns the P1 integration contract, recording and SOS delivery, and handles unavailable or failed transcription without blocking emergency messages.
- Preserve guest emergency SOS, SOS creation when GPS is unavailable, and the AI-independent basic SOS. Track citizen delivery progress and verified team rescue progress separately.
- Treat the four concept images as design references. Use illustrative township boundaries, teams, incidents, and locations for examples. Keep official contest rules and judging criteria pending until organizer materials are available.

## Updating the context

- Record approved scope changes in the specification and update related design and demo text in the same change.
- Mark proposed technology, data fields, and unresolved policies as such. Keep them open until they are confirmed.
- Preserve the Burmese-first interface direction and flag production wording that needs review.
- Check Markdown links and the consistency of priorities, examples, and demo steps before handing back changes.
