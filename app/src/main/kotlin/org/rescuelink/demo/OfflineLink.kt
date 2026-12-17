package org.rescuelink.demo

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import java.io.Closeable
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

@SuppressLint("MissingPermission") // MainActivity checks BLUETOOTH_CONNECT before starting a session.
internal class OfflineLink(
    private val adapter: BluetoothAdapter,
    private val peer: BluetoothDevice,
    private val citizen: Boolean,
    private val onConnected: () -> Unit,
    private val onMessage: (String) -> Unit,
    private val onClosed: () -> Unit,
) : Closeable {
    private val lock = Any()
    private val writer = Executors.newSingleThreadExecutor()
    private var closed = false
    private var server: BluetoothServerSocket? = null
    private var socket: BluetoothSocket? = null
    @Volatile private var output: DataOutputStream? = null

    fun start() {
        Thread({
            try {
                val connection = if (citizen) connectToTeam() else acceptCitizen()
                synchronized(lock) {
                    if (closed) throw IOException("Session closed")
                    output = DataOutputStream(connection.outputStream)
                }
                onConnected()
                val input = DataInputStream(connection.inputStream)
                while (true) {
                    val size = input.readInt()
                    if (size !in 1..MAX_MESSAGE_BYTES) throw IOException("Invalid message size")
                    val bytes = ByteArray(size)
                    input.readFully(bytes)
                    onMessage(String(bytes, Charsets.UTF_8))
                }
            } catch (_: IOException) {
                close()
            } catch (_: SecurityException) {
                close()
            }
        }, "RescueLink Bluetooth").start()
    }

    fun send(message: Message) {
        val bytes = message.encode().toByteArray(Charsets.UTF_8)
        require(bytes.size in 1..MAX_MESSAGE_BYTES)
        try {
            writer.execute {
                try {
                    val stream = output ?: return@execute
                    stream.writeInt(bytes.size)
                    stream.write(bytes)
                    stream.flush()
                } catch (_: IOException) {
                    close()
                }
            }
        } catch (_: RejectedExecutionException) {
            // The connection closed. The incident remains in its durable outbox.
        }
    }

    private fun connectToTeam(): BluetoothSocket {
        val connection = peer.createRfcommSocketToServiceRecord(SERVICE_ID)
        keepSocket(connection)
        connection.connect()
        return connection
    }

    private fun acceptCitizen(): BluetoothSocket {
        val listener = adapter.listenUsingRfcommWithServiceRecord("RescueLink demo", SERVICE_ID)
        synchronized(lock) {
            if (closed) {
                listener.close()
                throw IOException("Session closed")
            }
            server = listener
        }
        while (true) {
            val connection = listener.accept()
            if (connection.remoteDevice.address != peer.address) {
                connection.close()
                continue
            }
            keepSocket(connection)
            listener.close()
            return connection
        }
    }

    private fun keepSocket(connection: BluetoothSocket) = synchronized(lock) {
        if (closed) {
            connection.close()
            throw IOException("Session closed")
        }
        socket = connection
    }

    override fun close() {
        synchronized(lock) {
            if (closed) return
            closed = true
            output = null
            runCatching { server?.close() }
            runCatching { socket?.close() }
            writer.shutdownNow()
        }
        onClosed()
    }

    private companion object {
        const val MAX_MESSAGE_BYTES = 4096
        val SERVICE_ID: UUID = UUID.fromString("86281b5b-64d8-49c4-83c6-35d94491fa5b")
    }
}
