# RescueLink AI

RescueLink AI is an Android app proposal for disaster response in Myanmar. A citizen can send an SOS without an account. A verified rescue team can receive it, see where help is needed, and send back an update. When internet is unavailable, the two devices can exchange the SOS and the response directly when they can connect nearby.

**Stage** — One-Touch SOS demo. The app includes both roles, local storage, and direct offline exchange over paired Bluetooth. The rescue role uses a sample Maubin team and trusts only the peer selected on each phone for the demo. This is for test requests.

## Build and try the demo

Open the project in Android Studio and run `app`, or build a debug APK on Windows with `powershell -File .\build-demo.ps1`. The script uses the installed Android SDK, Kotlin compiler, and JDK. Its output is `app/build/local-demo/rescuelink-demo.apk`.

1. Install the same app on two Android phones and pair them in Android Bluetooth settings. Keep Bluetooth on and turn off internet access on both phones for the test.
2. On the first phone, choose **Rescue team**, select the paired citizen phone, and tap **Listen for citizen phone**. On the second, choose **Citizen**, select the paired rescue phone, and tap **Connect to rescue phone**.
3. Tap the citizen SOS button. The citizen should see **Saved by rescue phone** after delivery. Find the new request on the team phone and tap **Acknowledge SOS**. The citizen should see **Acknowledged** on the matching SOS, and the team should see delivery confirmed.
4. Test a disconnect by saving an SOS or acknowledgement while the phones are disconnected. Start listening again on the rescue phone, then reconnect on the citizen phone. The pending message should arrive under the original ID.

Both phones should keep the app open during this demo. Location permission is optional. The first slice uses Android SQLite and authenticated Bluetooth sockets between system-paired phones. Organization verification and township matching remain planned. [Android Bluetooth connection documentation](https://developer.android.com/develop/connectivity/bluetooth/connect-bluetooth-devices)

## Proposed contest demo

Use two nearby Android devices and sample Maubin data. Disable internet access on both devices while keeping the radios required for nearby transfer available. On the citizen device, send a guest One-Touch SOS and show the offline township match. On the verified team device, open the SOS and acknowledge it. Show the acknowledgement on the citizen device under the same SOS ID. This demonstrates the P0 offline round trip. A separate example can show Burmese voice or text extraction and how the team checks the original report when available.

The project scope comes from the supplied RescueLink AI brief and four concept images. Maubin examples are illustrative. The official contest rubric, deadlines, and submission requirements are open pending organizer materials.

## Review files

| File | Purpose |
| --- | --- |
| [spec.md](spec.md) | Product requirements, priorities, and P0 acceptance scenarios |
| [design.md](design.md) | Screen concepts, routing, transport, SOS data, and candidate stack |
| [agent.md](agent.md) | Instructions for updating the project context and for future development |
