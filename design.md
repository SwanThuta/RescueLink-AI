# RescueLink AI design

The interface and architecture below are proposals for implementing [spec.md](spec.md) after context review.

## App screens and references

| Screen or flow | Proposed behavior | Supplied concept |
| --- | --- | --- |
| Citizen home | Burmese-first prompt with a prominent One-Touch SOS, secondary voice/image/text actions, and GPS and Bluetooth readiness. | Images 1 and 2 |
| Citizen status | Show the saved incident and delivery progress, then show the team's latest verified update when received. | Images 1 and 3 |
| Team dashboard and incident details | Show an incident list, map location when available, structured emergency details, information sources, and original content when available. Provide acknowledgement and follow-up status actions. P1 adds a [suggested review priority](#p1-advanced-rescue-prioritization). | Images 1 and 3 |
| Offline relay | In the [P1 multi-hop relay flow](#p1-multi-hop-relay), intermediate phones store an SOS or status update and forward it when the next device is reachable. | Image 4 |

Counts, urgency labels, locations, and example reports shown in the concepts are illustrative. Burmese copy, accessibility, and accidental-tap handling are open for review.

## P0 user flows

These flows are planning proposals. Screen labels below describe the intended meaning. Burmese wording and the exact nearby connection controls remain open for review.

### Citizen flow — Create and track an SOS

1. Open the Burmese-first home screen and choose One-Touch SOS, text, voice, or image. A citizen can start without signing in. One-Touch SOS creates a preset request. The other options follow the [SOS processing flows](#p0-sos-processing-flows) and can add AI-derived details when available.
2. Attach GPS coordinates and accuracy if available. If GPS or AI is unavailable, the citizen can still create a basic SOS. The proposed [township matching flow](#p0-township-matching) lets the citizen add a township after saving the request.
3. Open the incident status screen after the app saves the request and assigns its SOS ID. Show **SOS Created**, then **Pending** while it waits for transfer. Reopen this same incident to check progress or retry delivery, using the original SOS ID.
4. Show delivery and rescue progress separately. Apply verified updates according to the [SOS status lifecycle](#sos-delivery-and-rescue-status-lifecycle) so a delayed message cannot make the displayed rescue status go backward.

### Rescue team flow — Receive and respond

1. Enter the Rescue Team view with a verified account. The [team verification flow](#p0-rescue-team-verification-and-basic-security) describes approval and proposed access checks for online and offline sessions.
2. Open the assigned or directly received SOS from the incident list. Review its township and map position when available, the request time, and the reported needs. Show AI-derived details as such and provide the original report where available.
3. Select **Acknowledge** after reviewing the request. As the response progresses, use **On the Way** and **Rescued** to report the corresponding events. Save each update against the same SOS ID so delivery can continue if the connection drops.
4. Show whether an update is waiting to be sent or has been transferred over the selected path. A team member can reopen the incident and see its latest status while an update is pending delivery to the citizen.

### Online exchange — Server between the two devices

| Step | Citizen | Rescue team |
| --- | --- | --- |
| 1. Send and route | Send the saved SOS and see server receipt once confirmed. | Receive the incident after the server matches the request to the assigned verified team. |
| 2. Review and respond | See the latest delivery progress while waiting for a team response. | Open the incident, acknowledge it, and send the update through the server. |
| 3. View the update | Receive an alert when available or reopen the SOS to load its latest verified status from the server. | See when the server has accepted the update. Later status updates follow the same path. |

Server receipt confirms that the request reached the server. **Acknowledged** appears after the team explicitly acknowledges the SOS and the citizen receives that update.

### Direct offline exchange — Two nearby devices

| Step | Citizen | Rescue team |
| --- | --- | --- |
| 1. Establish a nearby connection | Use the cached township match when available. The saved SOS stays pending while the device looks for a suitable nearby verified team device. | Make the Rescue Team device available for nearby exchange. |
| 2. Transfer and review | See direct team-device receipt once the receiving device confirms that it saved the SOS. | Receive and open the locally saved SOS. Review the report and select **Acknowledge**. |
| 3. Return the update | Receive the verified status directly and see it under the original SOS ID. | Send the saved status directly to the originating citizen device during the current connection or the next one. |
| 4. Reconnect if needed | Keep the SOS available and show the last verified status received. A request that has yet to transfer continues to show **Pending**. | Keep an unsent update pending until the devices reconnect or the online path becomes available. |

Direct offline transfer and direct status return are P0. See the [direct offline communication flow](#p0-direct-offline-communication) for discovery, receipts, and retries. Forwarding through intermediate phones is P1. If the same SOS later arrives online, keep a single incident keyed by its SOS ID.

## P0 SOS processing flows

AI adds information to a citizen's report. SOS creation, location capture, township matching, and delivery can proceed while AI is still running or unavailable. The citizen can send a basic SOS at any point in these flows. One-Touch SOS uses the preset request and bypasses AI entirely.

### Burmese voice SOS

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
- The proposed online flow can include the original text, audio, or image when available. For direct offline P0, plan for a basic SOS with any available compact text details, such as the citizen's text or a usable transcript. Set payload limits during review. [Full offline audio and image transfer](#p1-full-offline-media-transfer) remains P1.
- On the rescue screen, distinguish citizen input, AI-derived details, and fields that remain unknown. Show model confidence when available and flag uncertain output for review. If the original media did not transfer, indicate that it is unavailable on that device.
- Show whether processing is in progress, unavailable, or unsuccessful independently of SOS delivery and rescue progress. A model failure leaves an already saved SOS available under the same ID. Whether and how to share later AI results for that incident is open for review.

## P1 AI semantic compression

The proposed flow creates a compact report for transfers with limited payload space, including [P1 multi-hop relay](#p1-multi-hop-relay). Compression is optional. It can shorten the report text, while the basic SOS remains ready to send through the P0 paths. The original report stays associated with the same SOS and is available to the team when transfer and access allow it.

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
| Online · P0 | Citizen → server → assigned verified team | Team → server → citizen, with push notifications as a candidate alert |
| Direct offline · P0 | Citizen device → nearby verified team device | Team device → originating citizen device over a direct connection |
| Multi-hop offline · P1 | Citizen device → intermediate devices → team device | Team device → intermediate devices → originating citizen device |

Save pending SOS requests locally and retain their IDs across retries and transport changes. A server receipt, team-device receipt, and rescue acknowledgement each establish different events. A direct offline status update can reach the citizen when the two devices establish a connection. Showing verified rescue status requires a team update the app can authenticate.

## P0 direct offline communication

This proposed flow uses the Nearby Connections API as the candidate transport. It covers a citizen device and an eligible verified rescue-team device within direct connection range.

### Discover and connect

1. The citizen app saves the SOS and adds it to the local outbox before looking for a nearby team. The rescue app makes the device discoverable when its team is available for nearby exchange. Plan to start with active, foreground screens on both devices. If nearby access is unavailable or permission is denied, retain queued messages and show what needs to be enabled.
2. Discovery exposes the app service and role only. The citizen app uses the [cached township match](#p0-township-matching) and checks the team's identity after connection, before sharing the SOS. Keeping location, SOS IDs, and report details inside the verified exchange protects them from discovery broadcasts.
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

## P1 multi-hop relay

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

The baseline proposal covers direct device-to-device media transfer. Whether intermediate phones may carry protected media, and under what storage and expiry limits, remains open for the [P1 relay design](#p1-multi-hop-relay).

## P0 township matching

These are proposed routing rules for review. The SOS can be saved before its township or team is known. Keep the reported township, the selected team, and delivery progress separate so a match never implies the team received or acknowledged the request.

### Online matching

1. The server receives the SOS with its existing ID, any GPS coordinates and accuracy, and any township the citizen selected.
2. Use the server's township boundaries to resolve usable coordinates. When coordinates are missing or ambiguous, check the citizen's selected township against the server directory. Keep its source as citizen-reported.
3. Look up verified teams that cover the township. Prefer the assigned team if it is eligible to receive the SOS. Record the selected team and route the request to it. A server receipt can appear while the township or team is still unresolved.

### Offline matching

1. The app checks usable coordinates against preloaded township polygons in GeoJSON. If the point falls clearly inside one polygon, use that township ID. If GPS is missing or the match is ambiguous, offer the same optional township selection using the cached list.
2. Look up coverage and team verification in the cached directory. Treat last reported availability as a hint. The app can match a team while waiting for a nearby connection to an eligible device. If the cache cannot support a match, keep the SOS pending for a later match or server delivery.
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
2. Online, the server checks the registered directory and records the reassignment against the original SOS ID. Offline, the app considers only candidates in the cached directory and can transfer directly only to a reachable, verified team device. A failed connection leaves delivery pending. How long to wait before trying another team is open.
3. If there is no eligible replacement, retain the SOS and show that no team is assigned or that delivery to the selected team is still pending, as applicable. Retry when connection or directory information changes. If a team has already acknowledged the SOS, the proposed rule is to require a coordinated handoff before assigning another team.

For the Maubin demo, an SOS inside the sample Maubin boundary first matches the verified team assigned there. A neighboring-township team is considered only after eligible local options are exhausted and the fallback policy allows it. The demo uses illustrative coverage and availability.

## P0 rescue team verification and basic security

This is a proposed approval and verification flow. Verification determines who can receive protected incident details and issue rescue updates. Citizens can still create a basic SOS without an account.

### Team application and approval

| Step | Proposed flow |
| --- | --- |
| 1. Submit for review | The applicant provides the organization name, relevant township and requested coverage, and person-in-charge details. The application is **Pending review**. |
| 2. Review | An authorized reviewer checks the organization, its township coverage, and the person-in-charge's authority to represent it. The reviewer can request clarification, approve, or reject. Review is an administrative function outside the two app roles. |
| 3. Grant team access | Approval marks the team **Verified**, registers its approved coverage, and enables Rescue Team access for authorized members. A member can enroll a device for offline use while online. The server issues a time-limited credential that binds the enrolled device's public key to its team and permitted scope. |
| 4. Suspend or revoke | An authorized reviewer can suspend or revoke team access or revoke a lost device's credential. Record the reviewer, decision, and time. The server applies the change to online access and distributes updated verification data for offline devices to refresh. |

### Verify rescue updates online

1. An authenticated team member submits an update to the server for the existing `sos_id`. On every submission, the server checks active membership, current team verification, and whether that team is assigned to the incident or has an authorized handoff. Check incident access for reads as well as writes. [OWASP authorization guidance](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html#validate-the-permissions-on-every-request)
2. The server validates the requested status change and records the approved update with its `update_id` and authenticated team identity. If an identical update is resent, return the existing result. Reject a conflicting payload using the same update ID.
3. The citizen app loads verified status from the server through the originating device's access to that SOS. A push notification prompts the app to fetch the update. The SOS ID links the records, and guest status access requires a separate device-held proof scoped to the incident.

### Verify rescue updates directly offline

1. While online, devices obtain trusted issuer keys and time-bounded verification data, including known revocations. Before sharing an SOS, the citizen app checks the enrolled team's credential and verifies that the nearby peer controls the corresponding key and is eligible to receive the incident. A cached directory entry helps matching and supplies team context.
2. The team device signs the status update, including the message version, `sos_id`, `update_id`, `team_id`, status, and update timestamp. The citizen device verifies the credential, its scope and validity, and the signature over those fields before applying the update. It also checks that the team is authorized for this SOS and that the update has yet to be applied. [NIST Digital Signature Standard](https://csrc.nist.gov/pubs/fips/186-5/final)
3. Reject updates with an invalid signature, a known revoked credential, or a team outside the incident's authorized scope. If the credential is missing or expired, or the trust data is too old, leave verification pending until it can be checked online. Keep the last verified rescue status and withhold a delivery receipt for the new update. An SOS still waiting for transfer remains available for another eligible device or for online delivery. An offline device relies on its last trusted revocation information until it refreshes. [IETF guidance on revocation freshness](https://datatracker.ietf.org/doc/html/rfc5280#section-8)
4. When internet returns, refresh verification data and reconcile offline updates with the server using the original IDs and proof. If the server finds an authorization conflict, flag it for review and use the server's confirmed status for the online view.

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
| **Received by server · P0** | The server confirms that it saved the SOS. The request can still be waiting for township matching, team assignment, or team delivery. |
| **Relayed · P1** | An intermediate phone confirms that it saved the SOS for forwarding. |
| **Delivered to team device · P0/P1** | A matching receipt from the intended rescue team confirms it saved the SOS. The receipt can return through the server, a direct connection, or a P1 relay. |

After **SOS Created → Pending**, a matching server, relay, or team-device receipt adds its corresponding milestone. The paths can skip milestones. A direct offline exchange can go from **Pending** straight to **Delivered to team device**, and a P1 relay and the server can confirm separate copies in either order. Keep receipts by message, transport, and recipient. A later receipt or failed retry leaves stronger confirmation intact. If a new team takes over, track its delivery separately and keep the previous team's receipt in history.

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

Use the verified rescue stages and the incident's team assignment to decide what advances the display. Arrival order and a device's reported clock time alone do not determine which rescue status is current. For the planning walkthrough, deliver **On the Way** directly offline, then deliver the earlier **Acknowledged** event online and resend the same **On the Way** update. The citizen should still see **On the Way**, with one copy of each verified event in history.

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

### Sample JSON — One SOS across both P0 paths

The examples use illustrative Maubin data for a One-Touch SOS and its acknowledgement. Each block groups the two messages for readability. The SOS and the update travel separately, with `communication_mode` identifying the transport. The authentication value is a placeholder. The team proof format remains open for review.

#### Online — Citizen to server to team, then team to server to citizen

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

#### Direct offline — Citizen device to nearby team device and back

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
| Android app and local storage | Android Studio, Kotlin, Room / SQLite |
| Backend and geospatial storage | Python, FastAPI, PostgreSQL with PostGIS |
| Online alerts and nearby transfer | Firebase Cloud Messaging and Nearby Connections API |
| Offline maps and township boundaries | MapLibre and GeoJSON |
| Speech, language, and image processing | whisper.cpp, lightweight custom Burmese NLP, and MobileNet / LiteRT |
| Model training | Python and PyTorch |

## Open decisions

- Confirm launch coverage, boundary and team-directory sources, and cache refresh and expiry rules. Review the optional township picker, GPS accuracy and boundary ambiguity rules, and how to handle an SOS that remains unassigned after the server receives it.
- Define the order among eligible teams in the same or neighboring townships, how long to wait before treating a team as unreachable, and how to coordinate handoffs after acknowledgement.
- Confirm who reviews and revokes team access, what evidence is needed for approval, and the credential format, lifetime, refresh window, and offline handoff rules.
- Define how a guest device proves its identity when it reconnects, the permission prompts and background discovery behavior, receipt format, and retry timing. Review how to represent status corrections, incident reopening, and conflicting team updates during a handoff.
- For P1 relay, define how phones opt in, how protected messages and return references work offline, which paths are eligible, and what expiry, hop, and storage limits apply.
- Define which AI processing must run offline, direct offline limits for report text and transcripts, and whether later AI results should sync to an already delivered SOS. Agree on how to assess Burmese transcription, text extraction, and image classification on target devices.
- For P1 compression, agree on payload limits, the time budget, and how to evaluate whether Burmese summaries preserve critical facts and uncertainty.
- For P1 prioritization, agree with rescue teams on review groups, qualifying signals, wait-time handling, override permissions, and how to evaluate the ordering with sample incidents before operational use.
- For P1 media transfer, define supported formats, file and part size limits, partial-file retention, and whether relay phones can carry protected attachments.
- For P2 flood prediction, confirm data access, pilot rivers or catchments, supported forecast windows, local thresholds, uncertainty labels, and who reviews forecast quality and field discrepancies.
- For P2 route planning, confirm local closure and reopening sources, supported transport networks, resource reporting, freshness limits, and which team members can approve or change a route.
- Decide who can access location and original reports and how long each device and service retains them.
