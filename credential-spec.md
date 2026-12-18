# RescueLink AI — Rescue team credential specification

**Status:** Proposed v1 contract for team review

**Scope:** Administrator/backend approval, Android device enrollment, offline verification, revocation, and directory synchronization.

**Related documents:** [Product specification](spec.md) · [Application design](design.md) · [Current milestones](todo.md)

## 1. Shared responsibility

| Workstream | Responsibility |
| --- | --- |
| Administrator website and backend | Review rescue organizations, approve their coverage and devices, issue and renew signed credentials, publish trust and revocation information, and enforce authorization online. |
| Flutter mobile app | Generate and protect device keys, enroll rescue devices, cache signed records, verify credentials offline, encrypt SOS requests to eligible devices, and verify rescue updates. |
| GPS and township data team | Supply stable township identifiers, names, polygon boundaries, and versioned boundary datasets for both the backend and app. |

Citizens may create an SOS without an account, a team code, an internet connection, or a resolved location. The app saves the request immediately and waits for an eligible destination when it cannot yet verify one.

The existing v0.4.0 app uses locally shared test-team keys and an offline test network passphrase. This contract proposes production team approval in place of manual team-key enrollment. Production peer discovery and network admission are a separate integration decision.

## 2. Identity and cryptography

Each rescue phone has its own credential. A team can enroll multiple phones, each with an independent device identity and key pair. A lost phone can therefore be revoked individually.

| Field | Format / meaning |
| --- | --- |
| `team_id` | Stable server-assigned UUID string identifying the approved organization. |
| `device_id` | 64 lowercase hexadecimal characters, `SHA-256(raw_ed25519_public_key || raw_x25519_public_key)`. This matches the fingerprint already implemented in the mobile relay protocol. |
| `credential_id` | Unique server-assigned UUID string identifying one issuance. Renewal creates a new ID. |
| `township_id` | Stable, case-sensitive string provided by the township data team. Use the same ID in GeoJSON, the database, the directory, and credential coverage. Do not use translated township names as identifiers. |
| `device_public_keys.s` | Raw 32-byte Ed25519 public signing key, encoded as unpadded base64url. |
| `device_public_keys.x` | Raw 32-byte X25519 public key, encoded as unpadded base64url. |
| `kid` | Unique issuer key identifier used to find the appropriate trusted signing key. |
| `*_at_ms` | Integer Unix timestamp in UTC milliseconds. Expiry is exclusive. |

The mobile app generates Ed25519 and X25519 key pairs locally. Ed25519 authenticates signed SOS and status envelopes; X25519 supports end-to-end encryption. These algorithms match the current app. All private device keys remain in protected storage on the phone. The backend stores the two public keys and their fingerprint. [RFC 8037](https://www.rfc-editor.org/rfc/rfc8037.html) · [Current Flutter identity implementation](mobile/lib/relay_protocol.dart)

### Issuer signing format

Use a compact JSON Web Signature (JWS) containing a UTF-8 JSON payload. Use the fully specified JOSE algorithm `Ed25519`, with a raw 64-byte Ed25519 signature. All three compact segments use base64url without padding. The signer and verifier operate on the original compact header and payload segments, joined by one ASCII period, so they do not have to reproduce each other's JSON formatting. The protected header identifies the token type and issuer key. Require the exact algorithm, expected token type and known trusted `kid`; reject unknown algorithms, duplicate JSON keys and unsupported security-critical headers. [RFC 7515](https://www.rfc-editor.org/rfc/rfc7515.html) · [RFC 9864](https://www.rfc-editor.org/rfc/rfc9864.html)

For a Python backend, the implementation should use a maintained cryptographic library for Ed25519, X25519, HKDF and HMAC. Confirm the selected JOSE library supports the `Ed25519` algorithm identifier. Flutter can verify the same compact signing input with its existing `cryptography` dependency.

### Trusted issuer keys

- Bundle a RescueLink root public verification key and a baseline signed trust bundle with the application. Protect the root private key separately from the running API.
- Use separate operational signing keys for credential issuance, signed revocation snapshots, and directory publication. Keep the private keys in the backend's protected secret storage. The administrator website requests issuance through the backend.
- Publish a root-signed trust bundle (`typ: rescuelink-trust+jws`) with `schema_version: 1`, `issuer: "rescuelink-authority"`, a monotonically increasing `version`, `issued_at_ms`, `expires_at_ms`, and a `keys` array containing `kid`, `purpose` (`credential`, `revocation`, or `directory`), the raw Ed25519 `public_key`, `not_before_ms`, and `expires_at_ms`. The root's `kid` is pinned in the app along with its public key. The backend must publish the exact signed bundle for each version.
- The app accepts a newer bundle only after verifying its signature against the bundled root, its validity, and its version. A nearby phone may carry the same signed bundle. A credential can never introduce a new trusted root by embedding a public key.
- Rotate operational keys with overlap for existing credentials. Revoke compromised keys through signed trust/revocation data. Root-key replacement requires a trusted app update or another separately reviewed root-rotation process.

## 3. Rescue device credential

The issuer signs one credential for an approved rescue-team device. Its claims bind the organization, public keys, authorized territory, permitted operations, and validity period together. Use `typ: rescuelink-rescue-credential+jws` in the protected header.

### Example decoded protected header

```json
{
  "alg": "Ed25519",
  "kid": "credential-2027-01",
  "typ": "rescuelink-rescue-credential+jws"
}
```

### Example decoded payload

```json
{
  "schema_version": 1,
  "issuer": "rescuelink-authority",
  "credential_id": "d2eda540-0677-4d4d-a7c6-92941a0b890b",
  "team_id": "0d2e75af-22b4-4e4f-a844-04bd75bedb18",
  "organization_name": "Maubin Rescue Team",
  "device_id": "422e8dd4b8aed6b9cf40567efd79e9a4d5fb85412857331a2a9764e54add39f4",
  "device_public_keys": {
    "s": "11qYAYKxCrfVS_7TyWQHOg7hcvPapiMlrwIaaPcHURo",
    "x": "hSDwCYkwp1R0i33ctD73Wg2_Og0mOBr066SpjqqbTmo"
  },
  "coverage_township_ids": ["MM-AYY-MAUBIN"],
  "permissions": ["sos:receive", "sos:acknowledge", "sos:on_the_way", "sos:rescued"],
  "issued_at_ms": 1798761600000,
  "not_before_ms": 1798761600000,
  "expires_at_ms": 1799366400000
}
```

The example names, IDs and keys are illustrative test data. The township ID must be replaced with the GPS team's actual identifier. The example public keys and fingerprint are consistent; they are public test-vector keys and must never be used for a real rescue device. The JSON above is a decoded example. The credential exchanged by devices is the actual issuer-signed compact JWS string (`credential_jws`).

### Validation and scope

All the displayed fields are required in v1. The issuer derives the team name, approved coverage and permitted actions from its authoritative approval records rather than arbitrary enrollment input. The verifier recomputes the device fingerprint, checks key types and lengths, verifies the issuer key's purpose, checks validity and revocation data, and enforces each permission. Unknown permissions grant no access. Reject an empty coverage list or a township outside the approved scope.

The credential contains only public professional identity and routing information. Person-in-charge contact details, submitted identity evidence, member login data, and private approval notes remain in the administrator/backend records. Availability and resources can change independently of a credential and belong in the directory.

## 4. Approval, enrollment and renewal

1. A rescue organization submits its organization name, township coverage and person-in-charge details. An authorized administrator reviews the application, approves the organization and explicit coverage, or records a rejection.
2. An authorized member signs in on the rescue phone. The phone generates its device keys or reuses its existing protected keys, then requests an enrollment challenge using its public identity and selected approved `team_id`.
3. The backend verifies membership and supplies a unique single-use challenge, a random 32-byte nonce and an ephemeral X25519 public key. The challenge is valid for five minutes as a proposed starting value.
4. The phone returns proof of possession of both device private keys. The backend verifies the proofs, associates the device with the approved team and records the request. The device can receive a credential only when the organization, member and device are all authorized.
5. After device approval, the backend issues and saves the signed credential. The phone downloads it, verifies its signature and binding to its own keys, and stores the compact token. Repeated issue requests return the original result, so a lost response cannot create uncontrolled extra issuances.
6. Renew online using a fresh challenge for the same approved device. Recheck permission and coverage, issue a new credential ID, and keep the same `device_id` if the keys are unchanged. A replacement phone or key change requires a new device enrollment. A team with suspended or revoked access cannot renew.

### Enrollment proof contract

Let `nonce` and `server_x25519_public_key` be the unpadded base64url strings returned by the challenge endpoint. Construct the ASCII transcript below with LF line separators and no trailing LF. Each identifier is the exact string returned or confirmed by the server.

```text
rescuelink:device-enrollment:v1
<challenge_id>
<team_id>
<device_id>
<nonce>
<server_x25519_public_key>
```

- `signing_proof` is the unpadded base64url Ed25519 signature over the transcript bytes using the device signing key.
- `exchange_proof` demonstrates possession of the device exchange key. Both sides calculate the X25519 shared secret from their own private key and the other party's public key. Reject an invalid or all-zero shared secret. Derive 32 bytes using HKDF-SHA-256, salt equal to the decoded nonce bytes, and info equal to ASCII `rescuelink:enrollment-exchange:v1`. Compute HMAC-SHA-256 over the same transcript using that derived key; encode the 32-byte tag as unpadded base64url. The server compares it in constant time and discards the ephemeral key and challenge upon completion or expiry.
- The backend recomputes `device_id` from the submitted keys and binds the challenge to the authenticated member, requested team, device fingerprint and purpose (`enroll` or `renew`). Reject modified, expired or reused challenges. A retry after a successfully consumed challenge returns the persisted enrollment result only to the same authorized requester and for the identical proof.

Use this proposed enrollment proof with test fixtures reviewed by both teams before relying on it. The cryptographic primitives are standardized. [RFC 7748 – X25519](https://www.rfc-editor.org/rfc/rfc7748.html) · [RFC 5869 – HKDF](https://www.rfc-editor.org/rfc/rfc5869.html)

## 5. Offline verification and SOS routing

### A. Direct encounter with a rescue phone

1. The citizen app creates a local SOS with its original ID and resolves a township from GPS and cached GeoJSON, or from the optional citizen township picker. If the township remains unresolved, the request stays pending for matching.
2. The rescue phone presents its signed `credential_jws`, along with its most recent root-signed trust bundle and signed revocation snapshot when the citizen needs them.
3. The citizen app verifies the issuer chain using the bundled root, validates the credential signature, schema, validity and key binding, and checks permissions, known revocations, snapshot freshness and coverage.
4. The citizen sends a fresh random 32-byte challenge valid only for that encounter. The rescue device proves possession of its certified Ed25519 key by signing an ASCII transcript with LF separators and no trailing LF:

```text
rescuelink:offline-peer:v1
<challenge_id>
<nonce_base64url>
<citizen_device_id>
<rescue_device_id>
<credential_id>
```

   Verify the signature using the credential's `device_public_keys.s`, check that the device ID matches the presented credential and connection, and consume the challenge. Certificate validity and challenge proof are required for direct authorization. The credential's identity and keys determine the encrypted SOS target.
5. The app records the assignment (`sos_id`, `team_id`, `device_id`, `credential_id`, resolved `township_id`) and encrypts the SOS to the verified device's X25519 public key. The rescue team independently checks its own assignment and scope before accepting the incident. The original message ID persists across retries.

### B. Multi-hop relay and an empty team directory

An offline citizen may already have a signed rescue-device credential from the directory, or may receive an authentic credential and signed trust information carried by another phone. The app can validate the issuer, scope, device keys and revocation freshness without having the complete directory. The enrollment proof established control of the certified keys at issuance; an intermediate phone cannot provide a live proof on the rescue team's behalf.

Use the same `credential_jws`, `trust_bundle_jws` and `revocation_snapshot_jws` strings returned by the backend when exchanging these objects offline. Individual credentials and the smaller verification records should travel independently. The current SOS relay envelope has an 8 KiB wire-size limit; larger signed snapshots need a bounded chunked-transfer representation agreed by the mobile team. Verify the reconstructed object's signature and version before replacing cached trust data.

After verification, encrypt the SOS to the certified recipient's X25519 public key and allow relays to carry the encrypted envelope. A relay can forward public credentials and signed trust records and store encrypted SOS or response envelopes. It cannot read protected SOS data, claim the rescue identity, or produce a verified rescue response. Require independently signed team delivery/status evidence from the assigned certified device before marking the SOS as delivered to the team or advancing rescue status.

If no valid credential, trusted issuer, fresh verification data, or matching coverage is available, keep the SOS saved **Pending** and continue looking for eligible destinations. If a team is unavailable, seek another credential covering the same township. A neighboring team must explicitly cover that township under the approved fallback policy. Reassignment of an already encrypted or acknowledged SOS requires a separately authorized handoff and re-encryption; preserve its SOS ID and prior history.

### C. Authenticate rescue status updates

The current app already signs and encrypts its rescue envelopes and uses stable `sos_id` and update IDs. The production wire-format revision must also bind `team_id`, `credential_id` and the assigned `device_id` into the signed envelope or a signed assignment reference. An attached credential by itself is insufficient if its identity does not match the envelope signer and assignment. Define the new message version and exact signed header jointly with the mobile teammate before implementation.

For `Acknowledged`, `On the Way` and `Rescued`, the receiving citizen verifies the attached or cached credential, current validity and revocation data, the status permission, the original SOS assignment, the device key and the envelope signature. Validate the signed event time against its credential validity. A renewed credential may be used for later updates on the same assigned device when its team and scope remain valid. Another device from the same team requires an authorized assignment transfer before it issues updates for that SOS.

Keep delivery and rescue progress separate. A duplicate `update_id` with identical content is idempotent; conflicting content is rejected. A valid late earlier status may be recorded in history without reducing the latest verified stage. If trust is stale or a credential has expired when a delayed update arrives, retain it as verification pending for later online reconciliation and keep the last verified status. Do not treat a hop receipt as final verification of the update.

## 6. Expiry, revocation and offline freshness

### Proposed policy values for review

| Parameter | Initial proposal |
| --- | --- |
| Team device credential lifetime | Maximum 7 days |
| Refresh target | When internet becomes available, with a target of every 24 hours |
| Signed revocation snapshot validity | Maximum 7 days; publish a new snapshot immediately on a revocation or team-access change, and at least daily |
| Signed issuer trust bundle validity | Maximum 90 days, with overlapping key rotation |
| Directory freshness | Availability becomes stale after 24 hours; the actual authorization decision comes from the credential and revocation snapshot |
| Clock tolerance | Up to 5 minutes for ordinary clock skew; do not extend credential or snapshot expiry |

These values are a proposed balance between long outages and lost-device risk. Confirm them with the administrator and mobile owners before deployment.

### Revocation behavior

The administrator can revoke a credential, a device, an issuer signing key, or the whole team. Revoking a device blocks every credential for its fingerprint. Suspending a team blocks online issuance and access, revokes its outstanding credentials, and publishes the suspended team in the snapshot. Reinstating a team removes its suspension in a newer signed snapshot and requires fresh credentials. Permanent revocation remains blocked. The backend checks current authorization on every protected API request.

Publish a full signed snapshot (rather than a delta for v1) with `typ: rescuelink-revocations+jws` and a revocation-signing key specified by the trusted bundle. Example decoded payload:

```json
{
  "schema_version": 1,
  "issuer": "rescuelink-authority",
  "version": 42,
  "issued_at_ms": 1798761600000,
  "expires_at_ms": 1799366400000,
  "revoked_credentials": ["50be057d-989a-4418-9c73-15692a267288"],
  "revoked_devices": [],
  "revoked_issuer_kids": [],
  "revoked_teams": [],
  "suspended_teams": []
}
```

The example is a full snapshot of outstanding revocations. Include all revoked credentials that could still be used, all permanent device/team/key revocations, and all current team suspensions. Retain audit history and effective times on the server; publishing a new version must never remove a still-relevant permanent revocation. Every authorized change and issuance decision records the actor, reason, effective time and affected IDs.

### Mobile policy during an outage

- Verify snapshot signature, issuer-key purpose and validity before using it. Cache the highest accepted version for this authority. Reject rollback to lower versions and conflicting content at the same version. A 304 HTTP response or replay of an existing signed snapshot does not reset its expiry. A newer authentic snapshot may arrive from a relay or rescue phone while the citizen is offline.
- Check known revocations even when cached data is stale. Apply a known revocation immediately to new incident assignments and subsequent status verification. Preserve prior verified events as historical records. Do not share additional protected data with a known revoked device.
- An eligible team credential may be accepted offline while the credential, trusted issuer data and the most recent applicable snapshot are all valid. If the snapshot is missing or has expired, show verification pending and retain new SOS or status messages for later verification. A first-install citizen with no directory can use a valid signed snapshot supplied by an enrolled rescue phone.
- Use the Android clock, retain the latest trusted server/snapshot time as a lower bound, and use elapsed monotonic time when available. If the clock appears to roll back materially or cannot support a valid time check, defer verification until a trustworthy time is restored. A signed snapshot's time alone cannot establish the current time while fully offline.
- An offline phone cannot learn a new server-side revocation before receiving updated signed data. A newly revoked phone may therefore remain eligible under still-valid cached information. Short-lived credentials, signed snapshot expiry and peer-carried refreshes limit this exposure. When internet returns, the server reconciles the original incident/update IDs with authoritative approval history and flags conflicts for review. [RFC 5280, revocation freshness considerations](https://www.rfc-editor.org/rfc/rfc5280.html#section-8)

## 7. Proposed backend API contract

All endpoints below are relative to `/api/v1`. Use HTTPS and JSON with UTF-8. Admin and member operations require an authenticated bearer access token with the appropriate role, team membership and scope. Guest mobile devices can download the public signed verification records without an account. Maintain access control on the server for every protected endpoint, including reads.

| Method and endpoint | Caller | Request / response contract |
| --- | --- | --- |
| `POST /team-applications` | Applicant | Submit `organization_name`, `requested_township_ids`, person-in-charge details and supporting evidence. Return `application_id`, `status: pending`. |
| `POST /admin/team-applications/{application_id}/decision` | Admin | `decision: approved` or `rejected`, `approved_township_ids`, `reason`. Return decision, `team_id` when approved and review timestamp. |
| `POST /team/device-enrollments/challenges` | Authenticated member of an approved team | Submit `team_id`, `device_id`, `device_public_keys`, and `purpose: enroll` or `renew`. Return challenge (see example below). |
| `POST /team/device-enrollments/{challenge_id}/complete` | Same team member | Submit `signing_proof`, `exchange_proof`. Return `enrollment_id`, `status: pending` or `approved`, and `credential_jws` if issued. |
| `POST /admin/device-enrollments/{enrollment_id}/decision` | Admin | Approve or reject the device request, with `reason`. On approval, issue the credential atomically if all authorization checks pass. Return state and credential ID when issued. |
| `GET /team/device-enrollments/{enrollment_id}` | Authorized member of that team | Return enrollment state and `credential_jws` when approved. Used for first download and safe retry after connectivity interruption. |
| `GET /team/devices/{device_id}/credential` | Authorized member of that team | Return `credential_jws` for the current eligible issuance, or a status indicating expiry/revocation. Renew by repeating the challenge flow. |
| `POST /admin/revocations` | Admin | `{target_type, target_id, reason}` for `credential`, `device`, `issuer_key`, or `team`. Return `revocation_id`, `effective_at_ms`, and new snapshot version. |
| `POST /admin/teams/{team_id}/access` | Admin | `action: suspend` or `reinstate`, `reason`. Apply changes and return the resulting state and new revocation snapshot version. |
| `GET /offline/trust` | Any device | Return `{ "trust_bundle_jws": "<compact JWS>" }`. |
| `GET /offline/revocations` | Any device | Return `{ "revocation_snapshot_jws": "<compact JWS>" }`. |
| `GET /offline/team-directory` | Any device | Return `{ "directory_jws": "<compact JWS>" }`, a signed full directory snapshot. |

The administrator can use these endpoint names or propose equivalent routes before implementation. The mobile app requires the challenge/complete, credential retrieval, trust, revocation and directory response shapes to be agreed and stable. Approval and database implementation details remain the backend owner's responsibility.

### Enrollment challenge example

`POST /api/v1/team/device-enrollments/challenges`

```json
{
  "team_id": "0d2e75af-22b4-4e4f-a844-04bd75bedb18",
  "device_id": "422e8dd4b8aed6b9cf40567efd79e9a4d5fb85412857331a2a9764e54add39f4",
  "device_public_keys": {
    "s": "11qYAYKxCrfVS_7TyWQHOg7hcvPapiMlrwIaaPcHURo",
    "x": "hSDwCYkwp1R0i33ctD73Wg2_Og0mOBr066SpjqqbTmo"
  },
  "purpose": "enroll"
}
```

Example response shape (`201 Created`; the angle-bracket values represent generated bytes):

```json
{
  "challenge_id": "b95994f3-1ab9-4fb9-8154-ccb4380ac5d0",
  "team_id": "0d2e75af-22b4-4e4f-a844-04bd75bedb18",
  "device_id": "422e8dd4b8aed6b9cf40567efd79e9a4d5fb85412857331a2a9764e54add39f4",
  "nonce": "<32 random bytes, base64url>",
  "server_x25519_public_key": "<32 raw public-key bytes, base64url>",
  "expires_at_ms": 1798761900000
}
```

`POST /api/v1/team/device-enrollments/{challenge_id}/complete`

```json
{
  "signing_proof": "<64 signature bytes, base64url>",
  "exchange_proof": "<32 HMAC bytes, base64url>"
}
```

Example pending response (`202 Accepted`):

```json
{
  "enrollment_id": "68b3bacf-fe12-46c0-a296-26ccd2af2597",
  "status": "pending",
  "credential_jws": null
}
```

An approved enrollment response uses `status: approved` and returns the compact `credential_jws`. The app verifies the token itself before using it.

### Directory payload and township matching

Sign the decoded directory JSON with `typ: rescuelink-team-directory+jws`. Include `schema_version: 1`, `issuer`, a monotonic `version`, `issued_at_ms`, `expires_at_ms`, the matching `boundary_dataset_version`, and a `teams` array. Each approved team record includes `team_id`, `organization_name`, `coverage_township_ids`, optional `resources` (array of names), `availability` (`available`, `unavailable`, or `unknown`) and `availability_reported_at_ms` (nullable), plus a `devices` array containing objects with `device_id` and `credential_jws` for its active enrolled devices. A device credential is checked separately against the issuer and revocation records even if it appears in the directory. Publish no personal contact details or private approval evidence in the public offline directory.

The township data team supplies the identical `township_id` in GeoJSON feature properties and PostgreSQL/PostGIS records, using a versioned dataset. If a phone has an unknown boundary version or township identifier, retain the SOS as pending until it can resolve the coverage. Availability is a dated matching hint, never a substitute for authorization.

Cache and replace signed snapshots atomically after successful verification. Support `ETag` and `If-None-Match` for efficient refresh. An unchanged HTTP response does not extend the signed expiry. Agree on maximum directory size for the pilot and chunking/synchronization for larger datasets; individual credentials and small verification records can be carried through the offline relay separately from the full directory.

### Errors and request retries

Use a stable error shape, for example `{"error":{"code":"DEVICE_REVOKED","message":"Device approval has been revoked"}}`. Suggested codes are `INVALID_REQUEST` (400), `UNAUTHENTICATED` (401), `FORBIDDEN` or `DEVICE_REVOKED` (403), `NOT_FOUND` (404), `IDEMPOTENCY_CONFLICT` or `INVALID_TRANSITION` (409), `CHALLENGE_EXPIRED` (410), and `RATE_LIMITED` (429). For pending enrollment, return its actual state so the app can recover without resubmitting repeatedly.

Mutating approval, issuance and revocation requests use an `Idempotency-Key` UUID HTTP header. Store the request identity and result scoped to the authenticated actor and operation. Identical retries return the existing result; a different body under the same key returns 409. Persist issuance, revocation and audit decisions before reporting success. Apply authorization in the backend on every request even when the device has a valid offline credential.

## 8. Future local coordinator approval

The first integration targets backend-issued device credentials. For the planned all-offline scenario, a pre-authorized local coordinator can carry a backend-signed delegation and issue temporary team credentials limited to authorized townships, permitted actions and a short lifetime. The citizen must validate both signatures and check coordinator delegation revocation. The temporary credential cannot exceed the delegation's expiry or scope. The coordinator later submits issuance records for backend reconciliation.

The precise delegation token type, maximum temporary lifetime, coordinator key management and reconciliation API are follow-up decisions. A field-issued credential from an unrecognized issuer or without a valid delegation remains pending in v1. See the [local coordinator design](design.md#local-coordinator-offline-approval).

## 9. Acceptance tests and decisions to agree

Before using production verification, the backend and app teammates should share cross-language test fixtures consisting of a test issuer public key, exact signed compact strings, expected decoded claims, a valid device proof, and invalid variants. Include a known signed trust bundle and snapshot. The same fixture must pass verification in Python and Flutter. Use separate test keys and a test backend.

| Scenario | Expected behavior |
| --- | --- |
| Approved organization enrolls two phones | Separate device identifiers and credentials with the same team ID. |
| New team with valid credential and no cached directory | Citizen verifies a carried credential, trust data and coverage offline; SOS reaches the certified device. |
| Modified public key, credential or status, unknown issuer, or replayed challenge | Verification fails; existing saved SOS remains pending. |
| Expired credential/snapshot or uncertain device clock | No new verified assignment or rescue-stage advancement until verification is possible. |
| Revoked device, valid second device from same team | First phone fails verification; second remains eligible under its own credential. |
| Offline phone receives a newer signed revocation snapshot through a relay | Applies the revocation without requiring internet; rejects rollback to an older snapshot. |
| Team sends a signed update for a different citizen or without authorization | Update is rejected; the unrelated incident remains unchanged. |
| A later valid status arrives before an earlier one | Current rescue stage stays at the later status; each verified event appears once in history. |
| Network fails during enrollment or credential renewal | Retrying the identical request returns the existing result. |

Agree on these items before writing the integration:

- Backend owner: API base URL, member authentication, administrator approval rules, issuer/key storage, JWS algorithm support, key rotation, and publishing of signed records.
- Mobile and backend owners together: credential lifetime, revocation freshness policy, signed offline wire-version changes, renewal/handoff rules and shared test fixtures.
- Township owner: the definitive township ID format, GeoJSON property name and versioned boundary dataset.
- All owners: a pilot with enrolled devices and a citizen with an empty directory, offline reconnects, revoked and expired credentials, and signed status updates flowing directly and through relays.
