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
import android.location.Location
import android.os.Build
import android.os.PowerManager
import com.google.android.gms.location.CurrentLocationRequest
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import org.json.JSONArray
import org.json.JSONObject

/**
 * Location reminders: Android watches the places of open tasks
 * (lib/features/reminders/geofences.dart sends them) and wakes
 * [GeofenceReceiver] on arrival or departure, also while the app is closed.
 *
 * A place of a task with a date counts only from its time on ("notBefore"):
 * an alarm registers it then ([GeofenceArmReceiver]).
 *
 * Android also reports a transition from a coarse position. Its geofences
 * count a position as inside when the place lies within the position's
 * uncertainty, so the first fix from cell towers after a night in airplane
 * mode, kilometres wide, can "arrive" anywhere near. Each transition is
 * therefore checked against the position behind it, and where that is too
 * vague, against a fresh fix ([verify]).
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
    private const val KEY_ARMED = "armed"
    private const val KEY_CHECKS = "checks"
    private const val KEY_TO_REPORT = "toReport"
    private const val CHANNEL = "places"
    const val EXTRA_TASK_ID = "dev.todoapp.todo_app.TASK_ID"

    /**
     * An arrival counts once the phone stayed this long: a position that
     * only passes through, or a wrong one corrected a minute later, does not
     * remind.
     */
    private const val ARRIVAL_DWELL_MS = 2 * 60 * 1000

    /** Positions less certain than this (metres) decide nothing. */
    private const val MIN_ACCURACY_LIMIT = 100f

    /** How often a transition still unsure is checked again, and how long apart. */
    private const val CHECK_ATTEMPTS = 5
    private const val CHECK_INTERVAL_MS = 2 * 60 * 1000L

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

    /**
     * Registers the stored fences whose time has come, e.g. after a reboot,
     * and sets an alarm for the next one to come.
     */
    @SuppressLint("MissingPermission")
    fun register(context: Context) {
        val client = LocationServices.getGeofencingClient(context)
        val intent = geofenceIntent(context)
        client.removeGeofences(intent).addOnCompleteListener {
            val now = System.currentTimeMillis()
            val fired = firedKeys(context)
            val open = fences(context).filter { key(it) !in fired }
            armAt(context, open.map { notBefore(it) }.filter { it > now }.minOrNull())
            if (!hasPermission(context)) return@addOnCompleteListener
            val due = open.filter { notBefore(it) <= now }
            // A place whose time came since it was last registered: already
            // there then, the user has arrived as far as the task goes.
            val armed = prefs(context).getStringSet(KEY_ARMED, emptySet())!!
            val gated = due.filter { it.has("notBefore") }
            val fresh = gated.filter { key(it) !in armed && !it.getBoolean("leaving") }
            prefs(context).edit().putStringSet(KEY_ARMED, gated.map { key(it) }.toSet()).apply()
            val rest = due - fresh.toSet()
            if (rest.isNotEmpty()) client.addGeofences(request(rest, 0), intent)
            if (fresh.isNotEmpty()) {
                client.addGeofences(request(fresh, GeofencingRequest.INITIAL_TRIGGER_DWELL), intent)
            }
        }
    }

    private fun request(fences: List<JSONObject>, initialTrigger: Int): GeofencingRequest =
        GeofencingRequest.Builder()
            // Otherwise only transitions: a reminder for arriving somewhere
            // does not go off because the user is already there.
            .setInitialTrigger(initialTrigger)
            .addGeofences(fences.map { fence ->
                val leaving = fence.getBoolean("leaving")
                Geofence.Builder()
                    .setRequestId(fence.getString("id"))
                    .setCircularRegion(
                        fence.getDouble("latitude"),
                        fence.getDouble("longitude"),
                        fence.getDouble("radius").toFloat(),
                    )
                    .setTransitionTypes(
                        if (leaving) Geofence.GEOFENCE_TRANSITION_EXIT
                        else Geofence.GEOFENCE_TRANSITION_DWELL,
                    )
                    .setLoiteringDelay(ARRIVAL_DWELL_MS)
                    .setExpirationDuration(Geofence.NEVER_EXPIRE)
                    .build()
            })
            .build()

    /** Wakes [GeofenceArmReceiver] at [at], or never for null. */
    private fun armAt(context: Context, at: Long?) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = armIntent(context)
        if (at == null) {
            alarms.cancel(intent)
            return
        }
        // Exact: an arrival in the minutes after the time would be missed by
        // a late alarm, as the user is inside by then.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        }
    }

    /**
     * Android reported [ids] arriving or leaving, from [location]: remind of
     * those the position bears out, check the unsure ones with a fresh fix,
     * then call [done].
     */
    fun onTransition(context: Context, ids: List<String>, location: Location?, done: () -> Unit) {
        val byId = fences(context).associateBy { it.getString("id") }
        val fired = firedKeys(context)
        val now = System.currentTimeMillis()
        val triggered = ids.mapNotNull { byId[it] }
            .filter { key(it) !in fired && notBefore(it) <= now }
        val unsure = mutableListOf<JSONObject>()
        val confirmed = mutableListOf<JSONObject>()
        for (fence in triggered) {
            when (verify(fence, location)) {
                Verdict.YES -> confirmed.add(fence)
                Verdict.UNSURE -> unsure.add(fence)
                Verdict.NO -> {}
            }
        }
        onTriggered(context, confirmed)
        if (unsure.isEmpty()) {
            done()
            return
        }
        freshFix(context) { fix ->
            val again = mutableListOf<JSONObject>()
            val nowConfirmed = unsure.filter {
                when (verify(it, fix)) {
                    Verdict.YES -> true
                    Verdict.UNSURE -> { again.add(it); false }
                    Verdict.NO -> false
                }
            }
            onTriggered(context, nowConfirmed)
            checkLater(context, again.map { key(it) }, attempt = 1)
            done()
        }
    }

    /** Checks transitions left unsure again, with a fresh fix. */
    fun recheck(context: Context, done: () -> Unit) {
        val checks = JSONObject(prefs(context).getString(KEY_CHECKS, "{}")!!)
        prefs(context).edit().remove(KEY_CHECKS).apply()
        val fired = firedKeys(context)
        val pending = fences(context).filter { checks.has(key(it)) && key(it) !in fired }
        if (pending.isEmpty()) {
            done()
            return
        }
        freshFix(context) { fix ->
            val confirmed = mutableListOf<JSONObject>()
            for (fence in pending) {
                when (verify(fence, fix)) {
                    Verdict.YES -> confirmed.add(fence)
                    Verdict.UNSURE -> checkLater(context, listOf(key(fence)), checks.getInt(key(fence)) + 1)
                    Verdict.NO -> {}
                }
            }
            onTriggered(context, confirmed)
            done()
        }
    }

    private enum class Verdict { YES, NO, UNSURE }

    /**
     * Whether [location] shows the user arrived at or left [fence]; unsure
     * when it is too vague to tell.
     */
    private fun verify(fence: JSONObject, location: Location?): Verdict {
        if (location == null || !location.hasAccuracy()) return Verdict.UNSURE
        val radius = fence.getDouble("radius").toFloat()
        val accuracy = location.accuracy
        val distance = FloatArray(1).also {
            Location.distanceBetween(
                location.latitude, location.longitude,
                fence.getDouble("latitude"), fence.getDouble("longitude"), it,
            )
        }[0]
        val leaving = fence.getBoolean("leaving")
        // Clearly on the wrong side, however vague the position.
        if (!leaving && distance - accuracy > radius) return Verdict.NO
        if (leaving && distance + accuracy < radius) return Verdict.NO
        if (accuracy > maxOf(radius, MIN_ACCURACY_LIMIT)) return Verdict.UNSURE
        return when {
            !leaving && distance <= radius -> Verdict.YES
            leaving && distance > radius -> Verdict.YES
            else -> Verdict.UNSURE
        }
    }

    /** The position now, with GPS if need be; null without one in time. */
    @SuppressLint("MissingPermission")
    private fun freshFix(context: Context, done: (Location?) -> Unit) {
        if (!hasPermission(context)) {
            done(null)
            return
        }
        val request = CurrentLocationRequest.Builder()
            .setPriority(Priority.PRIORITY_HIGH_ACCURACY)
            .setMaxUpdateAgeMillis(30_000)
            .setDurationMillis(20_000)
            .build()
        LocationServices.getFusedLocationProviderClient(context)
            .getCurrentLocation(request, null)
            .addOnCompleteListener { task -> done(if (task.isSuccessful) task.result else null) }
    }

    /** Asks again in a while for [keys], up to [CHECK_ATTEMPTS] times. */
    private fun checkLater(context: Context, keys: List<String>, attempt: Int) {
        if (keys.isEmpty() || attempt > CHECK_ATTEMPTS) return
        val checks = JSONObject(prefs(context).getString(KEY_CHECKS, "{}")!!)
        keys.forEach { checks.put(it, attempt) }
        prefs(context).edit().putString(KEY_CHECKS, checks.toString()).apply()
        val alarms = context.getSystemService(AlarmManager::class.java)
        alarms.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            System.currentTimeMillis() + CHECK_INTERVAL_MS,
            checkIntent(context),
        )
    }

    /**
     * The fences that went off since the last call, each with the time
     * ("at"), as a JSON list: Dart marks their tasks as reminded, so other
     * devices stay quiet (GeofenceScheduler.update).
     */
    @Synchronized
    fun takeFired(context: Context): String {
        val fired = prefs(context).getString(KEY_TO_REPORT, "[]")!!
        prefs(context).edit().remove(KEY_TO_REPORT).commit()
        return fired
    }

    /** Fences went off: notify now, or once the phone is unlocked. */
    private fun onTriggered(context: Context, triggered: List<JSONObject>) {
        if (triggered.isEmpty()) return
        // Each place reminds once; changing the place arms it again.
        val fired = firedKeys(context) + triggered.map { key(it) }
        prefs(context).edit().putStringSet(KEY_FIRED, fired.toSet()).apply()
        report(context, triggered)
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

    @Synchronized
    private fun report(context: Context, triggered: List<JSONObject>) {
        val now = System.currentTimeMillis()
        val list = JSONArray(prefs(context).getString(KEY_TO_REPORT, "[]"))
        for (fence in triggered) {
            list.put(
                JSONObject()
                    .put("id", fence.getString("id"))
                    .put("latitude", fence.getDouble("latitude"))
                    .put("longitude", fence.getDouble("longitude"))
                    .put("leaving", fence.getBoolean("leaving"))
                    .put("notBefore", fence.optLong("notBefore", 0L))
                    .put("at", now),
            )
        }
        prefs(context).edit().putString(KEY_TO_REPORT, list.toString()).commit()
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

    /**
     * Each place reminds once: a key that changes (another place, or the
     * next date of a repeating task) arms it again. Fences without a time
     * keep the key they had before times existed, so none reminds twice.
     */
    private fun key(fence: JSONObject) = listOfNotNull(
        fence.getString("id"),
        fence.getDouble("latitude"),
        fence.getDouble("longitude"),
        fence.getBoolean("leaving"),
        fence.optLong("notBefore", 0L).takeIf { it != 0L },
    ).joinToString("|")

    private fun notBefore(fence: JSONObject) = fence.optLong("notBefore", 0L)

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

    private fun armIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        2,
        Intent(context, GeofenceArmReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun checkIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        3,
        Intent(context, GeofenceCheckReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

/** Receives arrivals and departures from Play services. */
class GeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) return
        val ids = event.triggeringGeofences?.map { it.requestId } ?: return
        // A fresh fix may take a while; Android gives a receiver a minute.
        val pending = goAsync()
        GeofenceReminders.onTransition(context, ids, event.triggeringLocation) { pending.finish() }
    }
}

/** Registers places whose time has come. */
class GeofenceArmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        GeofenceReminders.register(context)
    }
}

/** Checks arrivals and departures that were unsure, again. */
class GeofenceCheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        GeofenceReminders.recheck(context) { pending.finish() }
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
