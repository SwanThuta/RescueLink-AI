package org.rescuelink.demo

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.text.DateFormat
import java.util.Date
import java.util.Locale

@SuppressLint("MissingPermission") // Bluetooth and location actions each check their runtime permissions.
class MainActivity : Activity(), LocationListener {
    private val preferences by lazy { getSharedPreferences("demo", MODE_PRIVATE) }
    private val bluetooth by lazy { getSystemService(BluetoothManager::class.java)?.adapter }
    private val locations by lazy { getSystemService(LocationManager::class.java) }
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var store: SosStore
    private var pendingBluetoothAction: (() -> Unit)? = null
    private var citizen = true
    private var started = false
    private var session = 0
    private var link: OfflineLink? = null
    private var connected = false
    private var connectionStatus = "Disconnected"
    private var feedback: String? = null
    private var currentLocation: Location? = null
    private var locationLabel: TextView? = null
    private var scroll: ScrollView? = null

    private val retry = object : Runnable {
        override fun run() {
            flush()
            handler.postDelayed(this, 3_000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = SosStore(this)
        citizen = preferences.getBoolean("citizen", true)
    }

    override fun onStart() {
        super.onStart()
        started = true
        watchLocation()
        render()
        handler.post(retry)
    }

    override fun onStop() {
        started = false
        handler.removeCallbacks(retry)
        locations?.removeUpdates(this)
        stopLink()
        super.onStop()
    }

    override fun onDestroy() {
        store.close()
        super.onDestroy()
    }

    private fun peerKey() = if (citizen) "team_peer" else "citizen_peer"

    private fun pairedAddress() = preferences.getString(peerKey(), null)

    private fun readyBluetooth(action: (BluetoothAdapter) -> Unit) {
        val adapter = bluetooth
        if (adapter == null) {
            showFeedback("Bluetooth hardware is unavailable. Saved SOS requests stay on this phone.")
            return
        }
        if (Build.VERSION.SDK_INT >= 31 && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) !=
            PackageManager.PERMISSION_GRANTED) {
            pendingBluetoothAction = { readyBluetooth(action) }
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), BLUETOOTH_PERMISSION)
            return
        }
        if (!adapter.isEnabled) {
            showFeedback("Turn on Bluetooth and pair the two phones in Android Bluetooth settings.")
            return
        }
        action(adapter)
    }

    private fun choosePeer() = readyBluetooth { adapter ->
        val peers = adapter.bondedDevices.sortedBy { it.name ?: it.address }
        if (peers.isEmpty()) {
            showFeedback("Pair both phones in Android Bluetooth settings, then choose the paired phone here.")
        } else {
            val labels = peers.map { "${it.name ?: "Paired phone"} · ${it.address.takeLast(8)}" }.toTypedArray()
            AlertDialog.Builder(this).setTitle(if (citizen) "Choose the rescue phone" else "Choose the citizen phone")
                .setItems(labels) { _, index ->
                    stopLink()
                    preferences.edit().putString(peerKey(), peers[index].address)
                        .putString("${peerKey()}_label", labels[index]).apply()
                    feedback = null
                    render()
                }.show()
        }
    }

    private fun startLink() = readyBluetooth { adapter ->
        val peer = adapter.bondedDevices.firstOrNull { it.address == pairedAddress() }
        if (peer == null) {
            showFeedback("Choose the other paired phone before starting the connection.")
        } else {
            stopLink()
            val token = session
            connectionStatus = if (citizen) "Connecting to rescue phone…" else "Listening for citizen phone…"
            feedback = null
            link = OfflineLink(adapter, peer, citizen,
                onConnected = { onSession(token) {
                    connected = true
                    connectionStatus = "Connected directly over Bluetooth"
                    flush()
                    render()
                } },
                onMessage = { payload -> onSession(token) {
                    try {
                        store.receive(citizen, peer.address, Message.decode(payload))?.let { link?.send(it) }
                        render()
                    } catch (_: Exception) {
                        showFeedback("A message could not be saved or validated. No receipt was sent.")
                    }
                } },
                onClosed = { onSession(token) {
                    link = null
                    connected = false
                    connectionStatus = "Disconnected"
                    showFeedback("Pending messages are saved. Start listening on the team phone, then reconnect from the citizen phone.")
                } },
            ).also { it.start() }
            render()
        }
    }

    private fun onSession(token: Int, action: () -> Unit) = handler.post {
        if (started && token == session) action()
    }

    private fun stopLink() {
        session++
        link?.close()
        link = null
        connected = false
        connectionStatus = "Disconnected"
    }

    private fun flush() {
        val connection = link ?: return
        val peer = pairedAddress() ?: return
        if (!connected) return
        try {
            store.pending(citizen, peer).forEach(connection::send)
        } catch (_: Exception) {
            showFeedback("Could not read pending messages. Try reconnecting.")
        }
    }

    private fun createSos() {
        try {
            store.create(freshCoordinates())
            feedback = "SOS saved on this phone."
            flush()
            render()
        } catch (_: Exception) {
            showFeedback("The SOS could not be saved. Check available storage and try again.")
        }
    }

    private fun saveAcknowledgement(id: String) {
        try {
            if (store.acknowledge(id)) feedback = "Acknowledgement saved for the citizen phone."
            flush()
            render()
        } catch (_: Exception) {
            showFeedback("The acknowledgement could not be saved. Try again.")
        }
    }

    private fun hasLocationPermission() = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
        PackageManager.PERMISSION_GRANTED || checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
        PackageManager.PERMISSION_GRANTED

    private fun watchLocation() {
        val manager = locations ?: return
        manager.removeUpdates(this)
        if (!citizen || !hasLocationPermission()) return
        for (provider in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)) {
            runCatching {
                if (manager.isProviderEnabled(provider)) {
                    manager.getLastKnownLocation(provider)?.let(::onLocationChanged)
                    manager.requestLocationUpdates(provider, 5_000L, 5f, this)
                }
            }
        }
    }

    override fun onLocationChanged(location: Location) {
        if ((currentLocation?.elapsedRealtimeNanos ?: 0) <= location.elapsedRealtimeNanos) {
            currentLocation = location
            locationLabel?.text = locationStatus()
        }
    }

    private fun freshCoordinates(): Coordinates? {
        if (!hasLocationPermission()) return null
        val location = currentLocation ?: return null
        val age = SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos
        if (age !in 0..120_000_000_000L || !location.hasAccuracy()) return null
        return runCatching { Coordinates(location.latitude, location.longitude, location.accuracy.toDouble()) }.getOrNull()
    }

    private fun locationStatus() = if (freshCoordinates() != null) "Location ready · included when you send"
        else "Location unavailable · you can still send"

    @Deprecated("Activity permission callback for the dependency-free demo")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == BLUETOOTH_PERMISSION) {
            val action = pendingBluetoothAction
            pendingBluetoothAction = null
            if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) action?.invoke()
            else showFeedback("Nearby permission is unavailable. SOS requests can still be saved.")
        } else if (requestCode == LOCATION_PERMISSION) {
            watchLocation()
            render()
        }
    }

    private fun showFeedback(text: String) {
        feedback = text
        if (started) render()
    }

    private fun render() {
        val previousScroll = scroll?.scrollY ?: 0
        val page = column()
        val host = ScrollView(this).apply { isFillViewport = true; setBackgroundColor(BACKGROUND); addView(page) }
        scroll = host
        locationLabel = null
        if (Build.VERSION.SDK_INT >= 30) {
            host.setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                insets
            }
        }
        page.setPadding(dp(22), dp(20), dp(22), dp(32))
        text(page, "RescueLink AI", 16, MINT, bold = true)
        text(page, "Demo · Send test SOS requests only", 13, MUTED, top = 3)
        val roles = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        add(page, roles, top = 20)
        roleButton(roles, "Citizen", true)
        roleButton(roles, "Rescue team", false)
        if (citizen) {
            text(page, "အကူအညီ လိုအပ်ပါသလား။", 25, INK, bold = true, top = 24)
            button(page, "SOS  ·  အကူအညီတောင်းရန်", RED, 78, 12, ::createSos).textSize = 22f
            locationLabel = text(page, locationStatus(), 14, MUTED, top = 12)
            if (!hasLocationPermission()) button(page, "Enable optional location", PANEL, top = 8) {
                requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION), LOCATION_PERMISSION)
            }
        } else {
            text(page, DEMO_TEAM, 25, INK, bold = true, top = 24)
        }

        val controls = card(page)
        text(controls, "Direct offline connection", 17, INK, bold = true)
        text(controls, connectionStatus, 14, if (connected) MINT else MUTED, top = 6)
        text(controls, preferences.getString("${peerKey()}_label", "No paired phone selected")!!, 14, MUTED, top = 4)
        button(controls, "Choose paired phone", CONTROL, top = 10, action = ::choosePeer)
        val linkAction = when {
            link != null -> "Disconnect"
            citizen -> "Connect to rescue phone"
            else -> "Listen for citizen phone"
        }
        button(controls, linkAction, if (link == null) TEAL else CONTROL, top = 8) {
            if (link == null) startLink() else { stopLink(); render() }
        }
        button(controls, "Android Bluetooth settings", CONTROL, top = 8) {
            startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
        }
        feedback?.let { text(page, it, 14, MINT, top = 12).accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE }
        text(page, if (citizen) "Your SOS requests" else "Received SOS requests", 19, INK, bold = true, top = 24)
        val incidents = store.list(citizen)
        if (incidents.isEmpty()) text(page, if (citizen) "No SOS saved yet." else "No SOS received yet.", 15, MUTED, top = 8)
        incidents.forEach { incident -> showIncident(page, incident) }
        setContentView(host)
        host.post { host.scrollTo(0, previousScroll) }
    }

    private fun showIncident(page: LinearLayout, incident: Incident) {
        val section = card(page)
        text(section, "SOS · ${incident.sos.sosId.take(8)}", 17, INK, bold = true).apply {
            contentDescription = "SOS ID ${incident.sos.sosId}"
        }
        text(section, DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT).format(Date(incident.sos.createdAt)), 14, MUTED, top = 4)
        val position = incident.sos.location?.let {
            String.format(Locale.US, "%.5f, %.5f · ±%.0f m", it.latitude, it.longitude, it.accuracy)
        } ?: "Location not available"
        text(section, position, 14, MUTED, top = 4)
        if (citizen) {
            val status = when {
                incident.delivered -> "Delivery · Saved by rescue phone"
                incident.peer != null && incident.peer != pairedAddress() -> "Delivery · Pending with original paired phone"
                else -> "Delivery · Pending"
            }
            text(section, status, 15, MUTED, top = 10)
            text(section, if (incident.acknowledgement == null) "Rescue · Awaiting team response"
                else "Rescue · Acknowledged by $DEMO_TEAM", 16, if (incident.acknowledgement == null) INK else MINT, top = 5)
        } else {
            text(section, "Request · Please send help", 15, INK, top = 8)
            if (incident.acknowledgement == null) {
                button(section, "Acknowledge SOS", TEAL, top = 10) { saveAcknowledgement(incident.sos.sosId) }
            } else {
                text(section, if (incident.updateDelivered) "Acknowledgement · Delivered to citizen"
                    else "Acknowledgement · Pending delivery", 16, MINT, top = 10)
            }
        }
    }

    private fun roleButton(parent: LinearLayout, label: String, useCitizen: Boolean) {
        val view = makeButton(label, if (citizen == useCitizen) TEAL else PANEL, dp(52)) {
            if (citizen != useCitizen) {
                stopLink()
                citizen = useCitizen
                preferences.edit().putBoolean("citizen", citizen).apply()
                feedback = null
                watchLocation()
                render()
            }
        }
        view.isSelected = citizen == useCitizen
        parent.addView(view, LinearLayout.LayoutParams(0, dp(52), 1f).apply { if (!useCitizen) marginStart = dp(8) })
    }

    private fun card(parent: LinearLayout) = column().apply {
        background = shape(PANEL)
        setPadding(dp(16), dp(16), dp(16), dp(16))
        add(parent, this, top = 14)
    }

    private fun column() = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

    private fun text(parent: LinearLayout, value: String, size: Int, color: Int, bold: Boolean = false, top: Int = 0) =
        TextView(this).apply {
            text = value
            textSize = size.toFloat()
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
            add(parent, this, top)
        }

    private fun button(parent: LinearLayout, label: String, color: Int, height: Int = 48, top: Int = 0, action: () -> Unit) =
        makeButton(label, color, dp(height), action).also { add(parent, it, top, height = -2) }

    private fun makeButton(label: String, color: Int, height: Int, action: () -> Unit) = Button(this).apply {
        text = label
        isAllCaps = false
        textSize = 15f
        setTextColor(INK)
        gravity = Gravity.CENTER
        minHeight = height
        minimumHeight = height
        backgroundTintList = null
        background = android.graphics.drawable.RippleDrawable(
            android.content.res.ColorStateList.valueOf(0x33FFFFFF), shape(color), null,
        )
        setPadding(dp(10), dp(5), dp(10), dp(5))
        setOnClickListener { action() }
    }

    private fun add(parent: LinearLayout, child: View, top: Int, height: Int = -2) =
        parent.addView(child, LinearLayout.LayoutParams(-1, height).apply { topMargin = dp(top) })

    private fun shape(color: Int) = GradientDrawable().apply { setColor(color); cornerRadius = dp(16).toFloat() }
    private fun dp(value: Int) = (resources.displayMetrics.density * value + 0.5f).toInt()

    private companion object {
        const val BLUETOOTH_PERMISSION = 1
        const val LOCATION_PERMISSION = 2
        val BACKGROUND = Color.rgb(13, 24, 30)
        val PANEL = Color.rgb(26, 42, 49)
        val CONTROL = Color.rgb(41, 61, 67)
        val TEAL = Color.rgb(25, 103, 87)
        val MINT = Color.rgb(137, 226, 195)
        val RED = Color.rgb(180, 45, 50)
        val INK = Color.rgb(243, 247, 248)
        val MUTED = Color.rgb(178, 199, 204)
    }
}
