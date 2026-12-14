package dev.todoapp.todo_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import org.json.JSONArray
import org.json.JSONObject

/**
 * Location reminders: Android watches the places of open tasks
 * (lib/features/reminders/geofences.dart sends them) and wakes
 * [GeofenceReceiver] on arrival or departure, also while the app is closed.
 *
 * A reminder that fires while the screen is off or locked is held back and
 * shown once the phone is unlocked, so it is seen when the user looks at the
 * phone instead of buzzing in a pocket.
 */
object GeofenceReminders {
    private const val PREFS = "geofences"
    private const val KEY_FENCES = "fences"
    private const val KEY_FIRED = "fired"
    private const val KEY_HELD = "held"
    private const val CHANNEL = "places"
    const val EXTRA_TASK_ID = "dev.todoapp.todo_app.TASK_ID"

    /** Stores [json] (a list of fences) and registers them with Android. */
    fun set(context: Context, json: String) {
        prefs(context).edit().putString(KEY_FENCES, json).apply()
        register(context)
    }

    fun hasForegroundPermission(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    /** Watching places while the app is closed needs "allow all the time". */
    fun hasPermission(context: Context): Boolean {
        val fine = hasForegroundPermission(context)
        val background = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            context.checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        return fine && background
    }

    /** Registers the stored fences again, e.g. after a reboot. */
    @SuppressLint("MissingPermission")
    fun register(context: Context) {
        val client = LocationServices.getGeofencingClient(context)
        val intent = geofenceIntent(context)
        client.removeGeofences(intent).addOnCompleteListener {
            if (!hasPermission(context)) return@addOnCompleteListener
            val fired = firedKeys(context)
            val fences = fences(context).filter { key(it) !in fired }
            if (fences.isEmpty()) return@addOnCompleteListener
            val request = GeofencingRequest.Builder()
                // Only transitions: a reminder for arriving somewhere does
                // not go off because the user is already there.
                .setInitialTrigger(0)
                .addGeofences(fences.map { fence ->
                    Geofence.Builder()
                        .setRequestId(fence.getString("id"))
                        .setCircularRegion(
                            fence.getDouble("latitude"),
                            fence.getDouble("longitude"),
                            fence.getDouble("radius").toFloat(),
                        )
                        .setTransitionTypes(
                            if (fence.getBoolean("leaving")) Geofence.GEOFENCE_TRANSITION_EXIT
                            else Geofence.GEOFENCE_TRANSITION_ENTER,
                        )
                        .setExpirationDuration(Geofence.NEVER_EXPIRE)
                        .build()
                })
                .build()
            client.addGeofences(request, intent)
        }
    }

    /** A fence went off: notify now, or once the phone is unlocked. */
    fun onTriggered(context: Context, ids: List<String>) {
        val byId = fences(context).associateBy { it.getString("id") }
        val triggered = ids.mapNotNull { byId[it] }
        if (triggered.isEmpty()) return
        // Each place reminds once; changing the place arms it again.
        val fired = firedKeys(context) + triggered.map { key(it) }
        prefs(context).edit().putStringSet(KEY_FIRED, fired.toSet()).apply()
        val held = held(context).apply { triggered.forEach { put(it) } }
        prefs(context).edit().putString(KEY_HELD, held.toString()).apply()
        deliverIfUnlocked(context)
    }

    /**
     * Shows held reminders if the phone is unlocked; otherwise checks again
     * a little later.
     */
    fun deliverIfUnlocked(context: Context) {
        val held = held(context)
        if (held.length() == 0) return
        val power = context.getSystemService(PowerManager::class.java)
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        if (!power.isInteractive || keyguard.isKeyguardLocked) {
            // RTC, not RTC_WAKEUP: while the screen is off the alarm waits
            // for the next time the phone wakes anyway, so holding costs
            // nothing; with the screen on it checks every few seconds until
            // the phone is unlocked. Exact, because Android 12+ stretches
            // inexact windows to 10 minutes.
            val alarms = context.getSystemService(AlarmManager::class.java)
            val at = System.currentTimeMillis() + 3_000
            val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
            if (exact) {
                alarms.setExact(AlarmManager.RTC, at, recheckIntent(context))
            } else {
                alarms.set(AlarmManager.RTC, at, recheckIntent(context))
            }
            return
        }
        for (i in 0 until held.length()) notify(context, held.getJSONObject(i))
        prefs(context).edit().remove(KEY_HELD).apply()
    }

    private fun notify(context: Context, fence: JSONObject) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, context.getString(R.string.places_channel), NotificationManager.IMPORTANCE_HIGH),
            )
        }
        val open = PendingIntent.getActivity(
            context,
            fence.getInt("notificationId"),
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(EXTRA_TASK_ID, fence.getString("id")),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(context, CHANNEL)
        } else {
            android.app.Notification.Builder(context)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(fence.getString("title"))
            .setContentText(fence.getString("body"))
            .setCategory(android.app.Notification.CATEGORY_REMINDER)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        manager.notify(fence.getInt("notificationId"), notification)
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun fences(context: Context): List<JSONObject> {
        val array = JSONArray(prefs(context).getString(KEY_FENCES, "[]"))
        return (0 until array.length()).map { array.getJSONObject(it) }
    }

    private fun held(context: Context) = JSONArray(prefs(context).getString(KEY_HELD, "[]"))

    private fun firedKeys(context: Context): Set<String> =
        prefs(context).getStringSet(KEY_FIRED, emptySet())!!.toSet()

    private fun key(fence: JSONObject) = listOf(
        fence.getString("id"),
        fence.getDouble("latitude"),
        fence.getDouble("longitude"),
        fence.getBoolean("leaving"),
    ).joinToString("|")

    private fun geofenceIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, GeofenceReceiver::class.java),
        // Mutable: Play services adds the event to it.
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
    )

    private fun recheckIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        1,
        Intent(context, HeldReminderReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

/** Receives arrivals and departures from Play services. */
class GeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) return
        val ids = event.triggeringGeofences?.map { it.requestId } ?: return
        GeofenceReminders.onTriggered(context, ids)
    }
}

/** Checks again whether held reminders can be shown. */
class HeldReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        GeofenceReminders.deliverIfUnlocked(context)
    }
}

/** Geofences do not survive a reboot or an app update. */
class GeofenceBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        GeofenceReminders.register(context)
    }
}
