package dev.todoapp.todo_app

import android.annotation.SuppressLint
import android.content.Context
import android.location.Address
import android.location.Geocoder
import android.os.Handler
import android.os.Looper
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import java.util.Locale

/**
 * Finding places for location reminders without a map service of our own:
 * Android's geocoder for addresses, the fused provider for "here".
 */
object PlaceLookup {
    private val main = Handler(Looper.getMainLooper())

    /** Up to five places matching [query], as maps for the Dart side. */
    fun search(context: Context, query: String, done: (List<Map<String, Any>>) -> Unit) {
        Thread {
            val results = try {
                @Suppress("DEPRECATION")
                Geocoder(context, Locale.getDefault()).getFromLocationName(query, 5)
                    .orEmpty()
                    .map { place(it) }
            } catch (_: Exception) {
                // No network or no geocoder on this device.
                emptyList()
            }
            main.post { done(results) }
        }.start()
    }

    /** A one-line address for a position, or null. */
    fun address(context: Context, latitude: Double, longitude: Double, done: (String?) -> Unit) {
        Thread {
            val line = try {
                @Suppress("DEPRECATION")
                Geocoder(context, Locale.getDefault()).getFromLocation(latitude, longitude, 1)
                    ?.firstOrNull()
                    ?.let { title(it) }
            } catch (_: Exception) {
                null
            }
            main.post { done(line) }
        }.start()
    }

    /** The current position, or null without permission or a fix. */
    @SuppressLint("MissingPermission")
    fun current(context: Context, done: (Map<String, Double>?) -> Unit) {
        if (!GeofenceReminders.hasForegroundPermission(context)) {
            done(null)
            return
        }
        LocationServices.getFusedLocationProviderClient(context)
            .getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
            .addOnSuccessListener { location ->
                done(location?.let { mapOf("latitude" to it.latitude, "longitude" to it.longitude) })
            }
            .addOnFailureListener { done(null) }
    }

    private fun place(address: Address): Map<String, Any> = mapOf(
        "title" to title(address),
        "latitude" to address.latitude,
        "longitude" to address.longitude,
    )

    /** "Street 1, City" rather than the full postal address. */
    private fun title(address: Address): String {
        val street = listOfNotNull(address.thoroughfare, address.subThoroughfare)
            .joinToString(" ")
        val parts = listOfNotNull(
            address.featureName?.takeIf { it != address.subThoroughfare && it != street },
            street.ifEmpty { null },
            address.locality,
        )
        return parts.joinToString(", ").ifEmpty { address.getAddressLine(0) ?: "" }
    }
}
