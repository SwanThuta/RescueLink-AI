package org.rescuelink.demo

import java.time.Instant
import java.util.UUID
import org.json.JSONObject

internal const val DEMO_TEAM = "Maubin Demo Rescue Team"
private const val TEAM_ID = "RESCUE-MB-DEMO"

internal data class Coordinates(val latitude: Double, val longitude: Double, val accuracy: Double) {
    init {
        require(latitude in -90.0..90.0 && longitude in -180.0..180.0)
        require(accuracy.isFinite() && accuracy >= 0)
    }
}

internal sealed interface Message {
    val sosId: String

    data class Sos(override val sosId: String, val createdAt: Long, val location: Coordinates?) : Message
    data class SosReceipt(override val sosId: String) : Message
    data class Acknowledgement(override val sosId: String, val updateId: String, val updatedAt: Long) : Message
    data class UpdateReceipt(override val sosId: String, val updateId: String) : Message

    fun encode(): String = JSONObject().put("message_version", 1).put("sos_id", sosId).apply {
        when (val message = this@Message) {
            is Sos -> {
                put("kind", "sos")
                put("input_type", "one_touch")
                put("created_at", Instant.ofEpochMilli(message.createdAt).toString())
                message.location?.let {
                    put("location", JSONObject().put("latitude", it.latitude)
                        .put("longitude", it.longitude).put("accuracy_m", it.accuracy))
                }
            }
            is SosReceipt -> put("kind", "sos_receipt")
            is Acknowledgement -> {
                put("kind", "rescue_status_update")
                put("team_id", TEAM_ID)
                put("status", "acknowledged")
                put("update_id", message.updateId)
                put("updated_at", Instant.ofEpochMilli(message.updatedAt).toString())
            }
            is UpdateReceipt -> put("kind", "update_receipt").put("update_id", message.updateId)
        }
    }.toString()

    companion object {
        fun decode(payload: String): Message {
            val json = JSONObject(payload)
            require(json.getInt("message_version") == 1)
            val id = json.id("sos_id")
            return when (json.getString("kind")) {
                "sos" -> {
                    require(json.getString("input_type") == "one_touch")
                    val location = if (json.isNull("location")) null else json.getJSONObject("location").let {
                        Coordinates(it.getDouble("latitude"), it.getDouble("longitude"), it.getDouble("accuracy_m"))
                    }
                    Sos(id, json.time("created_at"), location)
                }
                "sos_receipt" -> SosReceipt(id)
                "rescue_status_update" -> {
                    require(json.getString("team_id") == TEAM_ID && json.getString("status") == "acknowledged")
                    Acknowledgement(id, json.id("update_id"), json.time("updated_at"))
                }
                "update_receipt" -> UpdateReceipt(id, json.id("update_id"))
                else -> error("Unknown message kind")
            }
        }

        private fun JSONObject.id(key: String): String = getString(key).also {
            require(UUID.fromString(it).toString() == it)
        }

        private fun JSONObject.time(key: String) = Instant.parse(getString(key)).toEpochMilli()
    }
}
