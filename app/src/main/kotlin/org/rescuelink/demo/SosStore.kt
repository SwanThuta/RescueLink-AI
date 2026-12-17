package org.rescuelink.demo

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.util.UUID

internal data class Incident(
    val sos: Message.Sos,
    val citizen: Boolean,
    val peer: String?,
    val delivered: Boolean,
    val acknowledgement: Message.Acknowledgement?,
    val updateDelivered: Boolean,
)

// The incident row is also the outbox. Saving and queueing a message are one database write.
internal class SosStore(context: Context) : SQLiteOpenHelper(context, "rescuelink.db", null, 1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE incidents (
                sos_id TEXT PRIMARY KEY NOT NULL,
                citizen INTEGER NOT NULL,
                peer TEXT,
                created_at INTEGER NOT NULL,
                latitude REAL,
                longitude REAL,
                accuracy REAL,
                delivered INTEGER NOT NULL DEFAULT 0,
                update_id TEXT,
                updated_at INTEGER,
                update_delivered INTEGER NOT NULL DEFAULT 0
            )""".trimIndent(),
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        error("Unsupported database upgrade from $oldVersion to $newVersion")
    }

    fun create(location: Coordinates?): String {
        val sos = Message.Sos(UUID.randomUUID().toString(), System.currentTimeMillis(), location)
        insert(sos, citizen = true, peer = null)
        return sos.sosId
    }

    fun list(citizen: Boolean): List<Incident> = readableDatabase.query(
        "incidents", null, "citizen = ?", arrayOf(if (citizen) "1" else "0"), null, null, "created_at DESC",
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(cursor.incident()) } }

    fun acknowledge(sosId: String): Boolean {
        val id = UUID.randomUUID().toString()
        val changed = writableDatabase.update("incidents", ContentValues().apply {
            put("update_id", id)
            put("updated_at", System.currentTimeMillis())
        }, "sos_id = ? AND citizen = 0 AND update_id IS NULL", arrayOf(sosId))
        return changed == 1
    }

    fun pending(citizen: Boolean, peer: String): List<Message> {
        if (citizen) {
            // Bind a request to the selected paired phone before sending its first copy.
            writableDatabase.update("incidents", ContentValues().apply { put("peer", peer) },
                "citizen = 1 AND peer IS NULL", null)
        }
        return list(citizen).filter { it.peer == peer }.mapNotNull {
            if (citizen) it.sos.takeUnless { _ -> it.delivered }
            else it.acknowledgement.takeUnless { _ -> it.updateDelivered }
        }
    }

    fun receive(citizen: Boolean, peer: String, message: Message): Message? {
        val existing = find(message.sosId)
        return when (message) {
            is Message.Sos -> {
                require(!citizen)
                if (existing == null) insert(message, citizen = false, peer = peer)
                else require(!existing.citizen && existing.peer == peer && existing.sos == message)
                Message.SosReceipt(message.sosId)
            }
            is Message.SosReceipt -> {
                require(citizen && existing?.citizen == true && existing.peer == peer)
                if (!existing.delivered) update(message.sosId, ContentValues().apply { put("delivered", 1) })
                null
            }
            is Message.Acknowledgement -> {
                require(citizen && existing?.citizen == true && existing.peer == peer)
                if (existing.acknowledgement == null) {
                    update(message.sosId, ContentValues().apply {
                        put("update_id", message.updateId)
                        put("updated_at", message.updatedAt)
                    })
                } else require(existing.acknowledgement == message)
                Message.UpdateReceipt(message.sosId, message.updateId)
            }
            is Message.UpdateReceipt -> {
                require(!citizen && existing?.citizen == false && existing.peer == peer &&
                    existing.acknowledgement?.updateId == message.updateId)
                if (!existing.updateDelivered) {
                    update(message.sosId, ContentValues().apply { put("update_delivered", 1) })
                }
                null
            }
        }
    }

    private fun insert(message: Message.Sos, citizen: Boolean, peer: String?) {
        writableDatabase.insertOrThrow("incidents", null, ContentValues().apply {
            put("sos_id", message.sosId)
            put("citizen", if (citizen) 1 else 0)
            put("peer", peer)
            put("created_at", message.createdAt)
            message.location?.let {
                put("latitude", it.latitude)
                put("longitude", it.longitude)
                put("accuracy", it.accuracy)
            }
        })
    }

    private fun update(id: String, values: ContentValues) {
        check(writableDatabase.update("incidents", values, "sos_id = ?", arrayOf(id)) == 1)
    }

    private fun find(id: String): Incident? = readableDatabase.query(
        "incidents", null, "sos_id = ?", arrayOf(id), null, null, null,
    ).use { if (it.moveToFirst()) it.incident() else null }

    private fun Cursor.incident(): Incident {
        val id = getString(0)
        val location = if (isNull(4)) null else Coordinates(getDouble(4), getDouble(5), getDouble(6))
        val acknowledgement = if (isNull(8)) null else Message.Acknowledgement(id, getString(8), getLong(9))
        return Incident(Message.Sos(id, getLong(3), location), getInt(1) == 1, getString(2),
            getInt(7) == 1, acknowledgement, getInt(10) == 1)
    }
}
