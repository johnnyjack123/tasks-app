package dev.todoapp.todo_app

import android.content.Context
import android.location.Location
import android.os.SystemClock
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.roundToInt

/**
 * A record of what Android reported about places and what the app made of
 * it ([GeofenceReminders]), for the user to save from the settings and send
 * when a location reminder misbehaved: those happen out and about, days
 * apart, where nothing else can be watched.
 *
 * Distances only, never coordinates, so the file does not tell where the
 * places or the phone are. It stays on the phone (outside Android's cloud
 * backup) until the user saves it.
 */
object PlaceLog {
    private const val FILE = "place-log.txt"
    private const val OLDER = "place-log.1.txt"

    /**
     * When the file is moved aside for a new one; with the one before, the
     * record holds about a week or two of everyday use.
     */
    private const val MAX_BYTES = 256 * 1024L

    private val stamp = SimpleDateFormat("yyyy-MM-dd HH:mm:ss Z", Locale.ROOT)

    @Synchronized
    fun add(context: Context, line: String) {
        try {
            val file = File(context.noBackupFilesDir, FILE)
            if (file.length() > MAX_BYTES) {
                val older = File(context.noBackupFilesDir, OLDER)
                older.delete()
                file.renameTo(older)
            }
            file.appendText("${stamp.format(Date())}  $line\n")
        } catch (_: Exception) {
            // A full disk must not keep a reminder from going off.
        }
    }

    /** The whole record, oldest first. */
    @Synchronized
    fun text(context: Context): String = listOf(OLDER, FILE)
        .map { File(context.noBackupFilesDir, it) }
        .filter { it.exists() }
        .joinToString("") { it.readText() }

    /** How [time] (epoch milliseconds) reads in the record. */
    fun time(time: Long): String = stamp.format(Date(time))

    /** A place as the record names it: its task, the kind and the radius. */
    fun name(fence: JSONObject): String {
        val kind = if (fence.optBoolean("leaving")) "leaving" else "arriving"
        return "\"${fence.optString("title")}\" ($kind, ${fence.optDouble("radius").roundToInt()} m)"
    }

    fun names(fences: Collection<JSONObject>): String = fences.joinToString(", ") { name(it) }

    /** Where [location] puts the phone from [fence]: distance, accuracy, age. */
    fun position(fence: JSONObject, location: Location?): String {
        if (location == null) return "none"
        val distance = FloatArray(1).also {
            Location.distanceBetween(
                location.latitude, location.longitude,
                fence.getDouble("latitude"), fence.getDouble("longitude"), it,
            )
        }[0].roundToInt()
        val accuracy = if (location.hasAccuracy()) "±${location.accuracy.roundToInt()} m" else "± unknown"
        val age = (SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos) / 1_000_000_000L
        return "$distance m from the centre $accuracy, ${age}s old"
    }
}
