package dev.todoapp.todo_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import com.google.android.gms.location.CurrentLocationRequest
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofenceStatusCodes
import com.google.android.gms.location.GeofencingClient
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.android.gms.tasks.Task
import com.google.android.gms.tasks.Tasks
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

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
 * mode, kilometres wide, can "arrive" anywhere near. Each report is
 * therefore checked with a fresh fix of the phone's own ([freshFix]), and
 * again later while that is too vague to tell ([recheck]). Where the fix
 * shows Android wrong, the place is given to Android anew, so that it starts
 * over and notices a real arrival or departure later ([startOver]).
 *
 * Leaving a place reminds only if the phone was there before, stayed two
 * minutes and was placed inside by a precise position ([KEY_PRESENT]). Such
 * a coarse "inside" followed by the next good fix outside makes Android
 * report a departure from a place kilometres away.
 *
 * Android forgets which side of a place the phone is on, and how long it has
 * been there, whenever the place is added anew; so places are only added and
 * removed as they change ([register]), not all again each time the app
 * starts, which lost an arrival when the app was opened right after it.
 *
 * A reminder that fires while the screen is off or locked is held back and
 * shown once the phone is unlocked, so it is seen when the user looks at the
 * phone instead of buzzing in a pocket.
 *
 * What happens is written to [PlaceLog], which the user can save from the
 * settings ([logReport]).
 */
object GeofenceReminders {
    private const val PREFS = "geofences"
    private const val KEY_FENCES = "fences"
    private const val KEY_FIRED = "fired"
    private const val KEY_HELD = "held"
    private const val KEY_TO_REPORT = "toReport"

    /**
     * Keys of the places with a date that were given to Android since their
     * time came: one given then counts the phone being there already as
     * arriving, one given again later (after location was off, say) not.
     */
    private const val KEY_ARMED = "armed"

    /** Checks still unsure, each with its kind, attempt and when it is due. */
    private const val KEY_CHECKS = "pendingChecks"

    /** Where 0.20 and older kept unsure checks; dropped, as they are minutes old at most. */
    private const val KEY_OLD_CHECKS = "checks"

    /**
     * Keys of the leaving places the phone was confirmed at: only a
     * departure from one of them reminds. Kept across registrations, unless
     * Android lost the places, when the phone may have left unseen.
     */
    private const val KEY_PRESENT = "present"

    /** The places Android holds, by id, as [signature]s. */
    private const val KEY_REGISTERED = "registered"

    /** When every place was last given to Android anew. */
    private const val KEY_REFRESHED = "refreshed"

    /**
     * How often every place is given to Android anew all the same: Play
     * services loses them when its data is cleared, which the app may not
     * tell. Rare, as each time forgets an arrival under way.
     */
    private const val REFRESH_INTERVAL_MS = 7 * 24 * 60 * 60 * 1000L

    /**
     * How soon a registration that failed (location off, say) is tried
     * again, the delay doubling up to [RETRY_MAX_MS] while it keeps failing,
     * as it does for good with Google's location accuracy turned off.
     */
    private const val RETRY_MS = 30 * 60 * 1000L
    private const val RETRY_MAX_MS = 12 * 60 * 60 * 1000L
    private const val KEY_RETRY_DELAY = "retryDelay"

    /**
     * When each place was last given to Android anew because Android was
     * wrong about it ([startOver]), by key.
     */
    private const val KEY_RESTARTED = "restarted"

    /**
     * A place is given anew for being wrong at most this often: a phone
     * lying near it may have Android report a stay again and again.
     */
    private const val RESTART_INTERVAL_MS = 30 * 60 * 1000L
    private const val CHANNEL = "places"
    const val EXTRA_TASK_ID = "dev.todoapp.todo_app.TASK_ID"

    /**
     * An arrival counts once the phone stayed this long: a position that
     * only passes through, or a wrong one corrected a minute later, does not
     * remind.
     */
    private const val ARRIVAL_DWELL_MS = 2 * 60 * 1000

    /**
     * Positions less certain than this (metres), or than the place's radius
     * if larger, up to [MAX_ACCURACY_LIMIT], decide nothing.
     */
    private const val MIN_ACCURACY_LIMIT = 100f

    /**
     * However large a place, a position vaguer than this decides nothing: a
     * place a kilometre wide must not take a cell tower's fix for "there".
     */
    private const val MAX_ACCURACY_LIMIT = 200f

    /**
     * How old the position Android reported with may be to stand in for a
     * fresh fix the phone could not get: Android gives apps in the
     * background a new position only a few times an hour.
     */
    private const val REPORTED_MAX_AGE_NANOS = 5 * 60 * 1_000_000_000L

    /**
     * How old a position kept by Android may be for a recheck: minutes after
     * the report, it is not the one reported, and a fix measured anew may
     * not be had in the background.
     */
    private const val RECHECK_MAX_AGE_MS = 60_000L

    /**
     * Minutes until an unsure check is made again, one per attempt: about an
     * hour in all, so a place reached indoors, where a precise fix may take
     * a while, still reminds.
     */
    private val CHECK_DELAYS_MINUTES = longArrayOf(2, 3, 5, 10, 15, 30)

    /**
     * A check missed by this much (the phone was off) is past its moment.
     * Generous, as Android may still hold back an alarm a while.
     */
    private const val CHECK_STALE_MS = 2 * 60 * 60 * 1000L

    /** What a report from Android, or a check of one, is about. */
    private enum class Kind {
        /** Android saw the phone stay at a place to remind of arriving at. */
        ARRIVE,

        /** Android saw the phone stay at a place to remind of leaving. */
        STAY,

        /** Android saw the phone leave a place it was confirmed at. */
        LEAVE,
    }

    private class Check(val fence: JSONObject, val kind: Kind, val attempt: Int)

    /**
     * Stores the fences of [json] and registers them with Android: its
     * "fences" are the places to watch, its "reminded" those of open tasks
     * that reminded already (GeofenceScheduler.update).
     *
     * A reminder held back for the unlock stays while its task stands at
     * that place: the app marks a place reminded as soon as it learns that
     * it went off, so the fence is no longer wanted long before the phone
     * may be unlocked. One for a task done, deleted or moved to another
     * place meanwhile goes, and so does the record of places that reminded,
     * which would grow by one with each date of a repeating task.
     */
    fun set(context: Context, json: String) {
        val given = JSONObject(json)
        prefs(context).edit().putString(KEY_FENCES, given.getJSONArray("fences").toString()).apply()
        val wanted = fences(context).map { key(it) }.toSet()
        val reminded = given.getJSONArray("reminded").let { list ->
            (0 until list.length()).map { key(list.getJSONObject(it)) }.toSet()
        }
        val held = held(context)
        val keptHeld = JSONArray()
        for (i in 0 until held.length()) {
            held.getJSONObject(i)
                .takeIf { key(it) in wanted || key(it) in reminded }
                ?.let { keptHeld.put(it) }
        }
        prefs(context).edit()
            .putString(KEY_HELD, keptHeld.toString())
            .putStringSet(KEY_FIRED, firedKeys(context).intersect(wanted))
            .apply()
        register(context)
    }

    /** Whether location is switched on; true where Android cannot say. */
    fun locationOn(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.P ||
            context.getSystemService(LocationManager::class.java)?.isLocationEnabled != false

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
     * Gives Android the stored fences whose time has come, adding and
     * removing only those that changed, and sets an alarm for the next one
     * to come; then calls [done]. [all]: Android holds none, after a reboot
     * or an app update.
     */
    fun register(context: Context, all: Boolean = false, done: () -> Unit = {}) {
        // One at a time: two overlapping ones would both add a new place,
        // and the second adding restarts Android's two minutes of staying.
        // Every caller is on the main thread.
        if (registering) {
            registerAgain = true
            registerAgainAll = registerAgainAll || all
            afterRegistering += done
            return
        }
        registering = true
        registerNow(context.applicationContext, all) {
            registering = false
            done()
            if (registerAgain) {
                val again = registerAgainAll
                val waiting = afterRegistering.toList()
                registerAgain = false
                registerAgainAll = false
                afterRegistering.clear()
                register(context, again) { waiting.forEach { it() } }
            }
        }
    }

    private var registering = false
    private var registerAgain = false
    private var registerAgainAll = false
    private val afterRegistering = mutableListOf<() -> Unit>()

    @SuppressLint("MissingPermission")
    private fun registerNow(context: Context, all: Boolean, done: () -> Unit) {
        // A reboot or a force stop (some battery savers do that) takes the
        // places' PendingIntent along, and with it every place Android held.
        val lost = all || PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, GeofenceReceiver::class.java),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_MUTABLE,
        ) == null
        if (lost) {
            forgetPlaces(context)
            // Their alarms went too.
            savePendingChecks(context, pendingChecks(context))
        }
        val now = System.currentTimeMillis()
        val fired = firedKeys(context)
        val open = fences(context).filter { key(it) !in fired && usable(it) }
        val next = open.map { notBefore(it) }.filter { it > now }.minOrNull()
        armAt(context, next)
        prefs(context).edit()
            .putStringSet(KEY_PRESENT, present(context).intersect(open.map { key(it) }.toSet()))
            .apply()
        if (!hasPermission(context)) {
            if (open.isNotEmpty()) {
                PlaceLog.add(context, "register: no permission to use the location all the time; ${open.size} place(s) not watched")
            }
            // Android watches nothing for the app without it; once it is
            // given again, every place is added anew.
            forgetPlaces(context)
            done()
            return
        }
        val refresh = lost || now - prefs(context).getLong(KEY_REFRESHED, 0L) > REFRESH_INTERVAL_MS
        if (refresh) {
            forgetPlaces(context)
            prefs(context).edit().putLong(KEY_REFRESHED, now).apply()
        }
        val due = open.filter { notBefore(it) <= now }
        val gated = due.filter { it.has("notBefore") }.map { key(it) }.toSet()
        val armed = prefs(context).getStringSet(KEY_ARMED, emptySet())!!.intersect(gated)
        prefs(context).edit().putStringSet(KEY_ARMED, armed).apply()

        val client = LocationServices.getGeofencingClient(context)
        val wanted = due.associateBy { it.getString("id") }
        val registered = registered(context)
        val stale = registered.keys.filter { id -> wanted[id]?.let { signature(it) } != registered[id] }
        val added = wanted.values.filter { registered[it.getString("id")] != signature(it) }
        if (stale.isNotEmpty() || added.isNotEmpty()) {
            val why = when {
                all -> "after a reboot or app update, "
                lost -> "Android had lost the places, "
                refresh -> "weekly refresh, "
                else -> ""
            }
            PlaceLog.add(
                context,
                "register: ${why}removing ${stale.size}, adding ${PlaceLog.names(added).ifEmpty { "none" }}" +
                    (next?.let { "; next place counts from ${PlaceLog.time(it)}" } ?: ""),
            )
        }
        val removal: Task<Void>? = when {
            refresh -> client.removeGeofences(geofenceIntent(context))
            stale.isNotEmpty() -> client.removeGeofences(stale.map(::requestId))
            else -> null
        }
        val addAll = {
            // Play services throws on what it will not watch, here inside
            // the removal's listener, where it would end the process at
            // every start; usable() keeps out what is known.
            try {
                forgetRegistered(context, stale)
                val (leaving, arriving) = added.partition { it.getBoolean("leaving") }
                // A place whose time came since it was last given to Android:
                // already there then, the user has arrived as far as the task
                // goes.
                val fresh = arriving.filter { it.has("notBefore") && key(it) !in armed }
                val adding = listOfNotNull(
                    add(context, client, arriving - fresh.toSet(), 0),
                    add(context, client, fresh, GeofencingRequest.INITIAL_TRIGGER_DWELL),
                    // Also when the phone is there already, so that leaving
                    // soon after counts: two minutes there confirm it was.
                    add(context, client, leaving, GeofencingRequest.INITIAL_TRIGGER_DWELL),
                )
                if (adding.isEmpty()) {
                    done()
                } else {
                    Tasks.whenAllComplete(adding).addOnCompleteListener {
                        // Location off, say: the places failed are not noted, so
                        // the retry adds them. Once per registration, so that
                        // its delay doubles once.
                        if (adding.any { !it.isSuccessful }) retryLater(context)
                        done()
                    }
                }
            } catch (error: RuntimeException) {
                PlaceLog.add(context, "Android refused the places: ${error.message}")
                done()
            }
        }
        if (removal == null) {
            addAll()
        } else {
            removal.addOnCompleteListener {
                if (!it.isSuccessful) PlaceLog.add(context, "Android could not remove places: ${it.exception?.message}")
                addAll()
            }
        }
    }

    /** Adds [fences] to Android, noting them once it took them; null for none. */
    @SuppressLint("MissingPermission")
    private fun add(
        context: Context,
        client: GeofencingClient,
        fences: List<JSONObject>,
        initialTrigger: Int,
    ): Task<Void>? {
        if (fences.isEmpty()) return null
        return client.addGeofences(request(fences, initialTrigger), geofenceIntent(context))
            .addOnSuccessListener {
                noteRegistered(context, fences)
                PlaceLog.add(context, "Android took ${fences.size} place(s)")
            }
            .addOnFailureListener { PlaceLog.add(context, "Android refused ${PlaceLog.names(fences)}: ${it.message}") }
    }

    /**
     * Android dropped every place, as when location is turned off
     * ([GeofenceStatusCodes.GEOFENCE_NOT_AVAILABLE]): they are added again
     * by the next registration, tried in a while.
     */
    fun onPlacesLost(context: Context) {
        PlaceLog.add(context, "Android dropped every place (location turned off?)")
        forgetPlaces(context)
        retryLater(context)
    }

    /**
     * Forgets what Android held, and that the phone was at any leaving
     * place: it may have left while Android was not watching.
     */
    private fun forgetPlaces(context: Context) {
        forgetRegistered(context)
        prefs(context).edit().remove(KEY_PRESENT).apply()
    }

    /** Forgets that Android holds [ids], or any place without them. */
    @Synchronized
    private fun forgetRegistered(context: Context, ids: Collection<String>? = null) {
        if (ids == null) {
            prefs(context).edit().remove(KEY_REGISTERED).apply()
            return
        }
        val registered = JSONObject(prefs(context).getString(KEY_REGISTERED, "{}")!!)
        ids.forEach { registered.remove(it) }
        prefs(context).edit().putString(KEY_REGISTERED, registered.toString()).apply()
    }

    @Synchronized
    private fun noteRegistered(context: Context, fences: List<JSONObject>) {
        val registered = JSONObject(prefs(context).getString(KEY_REGISTERED, "{}")!!)
        fences.forEach { registered.put(it.getString("id"), signature(it)) }
        val armed = prefs(context).getStringSet(KEY_ARMED, emptySet())!! +
            fences.filter { it.has("notBefore") }.map { key(it) }
        prefs(context).edit()
            .putString(KEY_REGISTERED, registered.toString())
            .putStringSet(KEY_ARMED, armed)
            .remove(KEY_RETRY_DELAY)
            .apply()
    }

    private fun registered(context: Context): Map<String, String> {
        val registered = JSONObject(prefs(context).getString(KEY_REGISTERED, "{}")!!)
        return registered.keys().asSequence().associateWith { registered.getString(it) }
    }

    /**
     * The id Android knows the place of [taskId] by. Play services takes at
     * most 100 characters, and a task's id is its UID, which other apps
     * may make longer (Outlook's run to over a hundred).
     */
    private fun requestId(taskId: String): String =
        if (taskId.length <= 100) {
            taskId
        } else {
            "#" + MessageDigest.getInstance("SHA-256")
                .digest(taskId.toByteArray())
                .joinToString("") { "%02x".format(it) }
        }

    /** Whether Play services takes [fence]: it throws on anything else. */
    private fun usable(fence: JSONObject): Boolean {
        val latitude = fence.optDouble("latitude", Double.NaN)
        val longitude = fence.optDouble("longitude", Double.NaN)
        val radius = fence.optDouble("radius", Double.NaN)
        return latitude in -90.0..90.0 && longitude in -180.0..180.0 &&
            radius.isFinite() && radius > 0
    }

    /** What Android was given for [fence]: a change means adding it anew. */
    private fun signature(fence: JSONObject) = "${key(fence)}|${fence.getDouble("radius")}"

    /** Registers again in a while ([GeofenceArmReceiver]), later each time it fails. */
    private fun retryLater(context: Context) {
        val delay = prefs(context).getLong(KEY_RETRY_DELAY, RETRY_MS)
        prefs(context).edit().putLong(KEY_RETRY_DELAY, (delay * 2).coerceAtMost(RETRY_MAX_MS)).apply()
        PlaceLog.add(context, "register again in ${delay / 60_000} min")
        context.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            System.currentTimeMillis() + delay,
            retryIntent(context),
        )
    }

    private fun request(fences: List<JSONObject>, initialTrigger: Int): GeofencingRequest =
        GeofencingRequest.Builder()
            // Otherwise only transitions: a reminder for arriving somewhere
            // does not go off because the user is already there.
            .setInitialTrigger(initialTrigger)
            .addGeofences(fences.map { fence ->
                val leaving = fence.getBoolean("leaving")
                Geofence.Builder()
                    .setRequestId(requestId(fence.getString("id")))
                    .setCircularRegion(
                        fence.getDouble("latitude"),
                        fence.getDouble("longitude"),
                        fence.getDouble("radius").toFloat(),
                    )
                    .setTransitionTypes(
                        // A leaving place reports a stay too, which shows
                        // that the phone was there ([KEY_PRESENT]).
                        if (leaving) Geofence.GEOFENCE_TRANSITION_EXIT or Geofence.GEOFENCE_TRANSITION_DWELL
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
     * Android reported the phone staying at (dwell) or leaving
     * ([transition]) the places [ids], from [reported]: checks each with a
     * fresh fix, then calls [done].
     */
    fun onTransition(
        context: Context,
        ids: List<String>,
        transition: Int,
        reported: Location?,
        done: () -> Unit,
    ) {
        val byId = fences(context).associateBy { requestId(it.getString("id")) }
        val fired = firedKeys(context)
        val present = present(context)
        val now = System.currentTimeMillis()
        val exit = transition == Geofence.GEOFENCE_TRANSITION_EXIT
        val what = if (exit) "left" else "stayed at"
        val checks = ids.mapNotNull { id ->
            val fence = byId[id]
            if (fence == null) {
                PlaceLog.add(context, "Android: $what a place no longer sent ($id), ignored")
                return@mapNotNull null
            }
            PlaceLog.add(context, "Android: $what ${PlaceLog.name(fence)}, by a position ${PlaceLog.position(fence, reported)}")
            val leaving = fence.getBoolean("leaving")
            val ignored = when {
                key(fence) in fired -> "it reminded already"
                notBefore(fence) > now -> "its time has not come"
                exit && !leaving -> "not a place to remind of leaving"
                // Android's own "inside" may have come from a fix
                // kilometres wide; without a stay confirmed here there
                // was no departure.
                exit && key(fence) !in present -> "no stay there was confirmed"
                else -> null
            }
            if (ignored != null) {
                PlaceLog.add(context, "  ignored: $ignored")
                return@mapNotNull null
            }
            Check(fence, if (exit) Kind.LEAVE else if (leaving) Kind.STAY else Kind.ARRIVE, attempt = 0)
        }
        if (checks.isEmpty()) {
            done()
            return
        }
        // Measured anew, never the very position Android reported.
        freshFix(context, maxAgeMs = 0) { fix ->
            val wrong = settle(context, checks, fix, reported)
            startOver(context, wrong, done)
        }
    }

    /** Makes the checks that are due again, with a fresh fix. */
    fun recheck(context: Context, done: () -> Unit) {
        val now = System.currentTimeMillis()
        val (due, later) = pendingChecks(context).partition { it.getLong("due") <= now + 30_000 }
        savePendingChecks(context, later)
        if (due.isNotEmpty()) PlaceLog.add(context, "recheck: ${due.size} due")
        val byKey = fences(context).associateBy { key(it) }
        val fired = firedKeys(context)
        val present = present(context)
        val checks = due.mapNotNull { stored ->
            val fence = byKey[stored.getString("key")] ?: return@mapNotNull null
            val kind = Kind.valueOf(stored.getString("kind"))
            if (key(fence) in fired || (kind == Kind.LEAVE && key(fence) !in present)) return@mapNotNull null
            // Missed by far, as the phone was off: where it is now says
            // nothing about then.
            if (stored.getLong("due") < now - CHECK_STALE_MS) {
                val late = (now - stored.getLong("due")) / 60_000
                PlaceLog.add(context, "  $kind ${PlaceLog.name(fence)}: $late min late, dropped")
                if (kind == Kind.LEAVE) notePresence(context, fence, false)
                return@mapNotNull null
            }
            Check(fence, kind, stored.getInt("attempt"))
        }
        if (checks.isEmpty()) {
            done()
            return
        }
        freshFix(context, maxAgeMs = RECHECK_MAX_AGE_MS) { fix ->
            val wrong = settle(context, checks, fix, reported = null)
            startOver(context, wrong, done)
        }
    }

    /**
     * Decides [checks] by [fix]: reminds of arrivals and departures it bears
     * out, notes stays, and asks again later about those still unsure.
     * Returns the places Android is wrong about.
     */
    private fun settle(
        context: Context,
        checks: List<Check>,
        fix: Location?,
        reported: Location?,
    ): List<JSONObject> {
        val reminded = mutableListOf<JSONObject>()
        val unsure = mutableListOf<Check>()
        val wrong = mutableListOf<JSONObject>()
        for (check in checks) {
            val verdict = judge(check, fix, reported)
            PlaceLog.add(
                context,
                "  ${check.kind} ${PlaceLog.name(check.fence)}, check ${check.attempt + 1}: $verdict" +
                    " (own fix ${PlaceLog.position(check.fence, fix)})",
            )
            when (verdict) {
                Verdict.YES -> if (check.kind == Kind.STAY) notePresence(context, check.fence, true) else reminded.add(check.fence)
                Verdict.NO -> {
                    // Clearly elsewhere now: a departure reported later
                    // would not be from a stay there.
                    if (check.kind == Kind.STAY) notePresence(context, check.fence, false)
                    wrong.add(check.fence)
                }
                Verdict.UNSURE -> unsure.add(check)
            }
        }
        onTriggered(context, reminded)
        checkLater(context, unsure)
        return wrong
    }

    /**
     * Gives the places [wrong] to Android anew, then calls [done]: Android
     * still believes the phone on the side it reported, and would not
     * report a real arrival or departure until it was proven wrong.
     */
    private fun startOver(context: Context, wrong: List<JSONObject>, done: () -> Unit) {
        val now = System.currentTimeMillis()
        val restarted = JSONObject(prefs(context).getString(KEY_RESTARTED, "{}")!!)
        val due = wrong.filter { now - restarted.optLong(key(it), 0L) > RESTART_INTERVAL_MS }
        val waiting = wrong - due.toSet()
        if (waiting.isNotEmpty()) {
            PlaceLog.add(context, "  Android was wrong; handed over anew less than 30 min ago: ${PlaceLog.names(waiting)}")
        }
        if (due.isNotEmpty()) PlaceLog.add(context, "  Android was wrong; handing over anew: ${PlaceLog.names(due)}")
        if (due.isEmpty()) {
            done()
            return
        }
        // Only the places still watched, so the record stays small.
        val watched = fences(context).map { key(it) }.toSet()
        val kept = JSONObject()
        restarted.keys().asSequence().filter { it in watched }.forEach { kept.put(it, restarted.getLong(it)) }
        due.forEach { kept.put(key(it), now) }
        prefs(context).edit().putString(KEY_RESTARTED, kept.toString()).apply()
        forgetRegistered(context, due.map { it.getString("id") })
        register(context, done = done)
    }

    private enum class Verdict { YES, NO, UNSURE }

    /**
     * What the fresh [fix] says about [check]. Only where it is too vague or
     * missing, the precise position Android [reported] with may confirm it,
     * if recent: never deny it, as a fix that only Android saw is what led
     * astray before.
     */
    private fun judge(check: Check, fix: Location?, reported: Location?): Verdict {
        val inside = check.kind != Kind.LEAVE
        val fresh = verify(check.fence, fix, inside)
        if (fresh != Verdict.UNSURE || reported == null) return fresh
        val age = SystemClock.elapsedRealtimeNanos() - reported.elapsedRealtimeNanos
        if (age > REPORTED_MAX_AGE_NANOS) return Verdict.UNSURE
        return if (verify(check.fence, reported, inside) == Verdict.YES) Verdict.YES else Verdict.UNSURE
    }

    private fun notePresence(context: Context, fence: JSONObject, there: Boolean) {
        val present = present(context)
        val updated = if (there) present + key(fence) else present - key(fence)
        if (updated != present) {
            PlaceLog.add(context, "  stay at ${PlaceLog.name(fence)} ${if (there) "confirmed" else "forgotten"}")
        }
        prefs(context).edit().putStringSet(KEY_PRESENT, updated).apply()
    }

    /**
     * Whether [location] shows the phone [inside] [fence] or outside it;
     * unsure when it is too vague to tell.
     */
    private fun verify(fence: JSONObject, location: Location?, inside: Boolean): Verdict {
        if (location == null || !location.hasAccuracy()) return Verdict.UNSURE
        val radius = fence.getDouble("radius").toFloat()
        val accuracy = location.accuracy
        val distance = FloatArray(1).also {
            Location.distanceBetween(
                location.latitude, location.longitude,
                fence.getDouble("latitude"), fence.getDouble("longitude"), it,
            )
        }[0]
        // Clearly on the wrong side, however vague the position.
        if (inside && distance - accuracy > radius) return Verdict.NO
        if (!inside && distance + accuracy < radius) return Verdict.NO
        val limit = maxOf(radius, MIN_ACCURACY_LIMIT).coerceAtMost(MAX_ACCURACY_LIMIT)
        if (accuracy > limit) return Verdict.UNSURE
        return when {
            inside && distance <= radius -> Verdict.YES
            !inside && distance > radius -> Verdict.YES
            else -> Verdict.UNSURE
        }
    }

    /**
     * The position now, with GPS if need be, at most [maxAgeMs] old; null
     * without one in time. The 20 s fit the minute Android gives a receiver
     * of a broadcast sent in the background, as Play services' and the
     * alarms' are.
     */
    @SuppressLint("MissingPermission")
    private fun freshFix(context: Context, maxAgeMs: Long, done: (Location?) -> Unit) {
        if (!hasPermission(context)) {
            done(null)
            return
        }
        val request = CurrentLocationRequest.Builder()
            .setPriority(Priority.PRIORITY_HIGH_ACCURACY)
            .setMaxUpdateAgeMillis(maxAgeMs)
            .setDurationMillis(20_000)
            .build()
        LocationServices.getFusedLocationProviderClient(context)
            .getCurrentLocation(request, null)
            .addOnCompleteListener { task -> done(if (task.isSuccessful) task.result else null) }
    }

    /** Asks about [checks] again after their next delay, as long as attempts are left. */
    private fun checkLater(context: Context, checks: List<Check>) {
        if (checks.isEmpty()) return
        val now = System.currentTimeMillis()
        val pending = pendingChecks(context).toMutableList()
        for (check in checks) {
            val next = check.attempt + 1
            // One check per place and kind: a newer report replaces it.
            pending.removeAll { it.getString("key") == key(check.fence) && it.getString("kind") == check.kind.name }
            if (next > CHECK_DELAYS_MINUTES.size) {
                PlaceLog.add(context, "  ${check.kind} ${PlaceLog.name(check.fence)}: still unsure after $next checks, given up")
                // Never made out: a stay that cannot be confirmed later
                // should not let a departure remind days after.
                if (check.kind == Kind.LEAVE) notePresence(context, check.fence, false)
                continue
            }
            PlaceLog.add(context, "  ${check.kind} ${PlaceLog.name(check.fence)}: again in ${CHECK_DELAYS_MINUTES[next - 1]} min")
            pending.add(
                JSONObject()
                    .put("key", key(check.fence))
                    .put("kind", check.kind.name)
                    .put("attempt", next)
                    .put("due", now + CHECK_DELAYS_MINUTES[next - 1] * 60_000),
            )
        }
        savePendingChecks(context, pending)
    }

    private fun pendingChecks(context: Context): List<JSONObject> {
        val array = JSONArray(prefs(context).getString(KEY_CHECKS, "[]"))
        return (0 until array.length()).map { array.getJSONObject(it) }
    }

    /** Stores [pending] and wakes [GeofenceCheckReceiver] when the first is due. */
    private fun savePendingChecks(context: Context, pending: List<JSONObject>) {
        prefs(context).edit()
            .putString(KEY_CHECKS, JSONArray(pending).toString())
            .remove(KEY_OLD_CHECKS)
            .apply()
        val alarms = context.getSystemService(AlarmManager::class.java)
        val next = pending.minOfOrNull { it.getLong("due") }
        if (next == null) {
            alarms.cancel(checkIntent(context))
            return
        }
        // Exact where allowed: Android 12+ gives an app it rates as used
        // rarely only one or two inexact alarms an hour.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, checkIntent(context))
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, checkIntent(context))
        }
    }

    /**
     * The place log, headed by the phone's settings that matter for places
     * and the state of each place now: what the user saves and sends.
     */
    fun logReport(context: Context): String {
        val lines = mutableListOf(
            "Tasks place log, saved ${PlaceLog.time(System.currentTimeMillis())}",
            "Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT}), ${Build.MANUFACTURER} ${Build.MODEL}",
            "Location all the time: ${hasPermission(context)}, precise: ${hasForegroundPermission(context)}",
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            lines += "Location on: ${locationOn(context)}"
            val bucket = context.getSystemService(UsageStatsManager::class.java).appStandbyBucket
            lines += "Standby bucket: $bucket (10 active, 20 working set, 30 frequent, 40 rare, 45 restricted)"
        }
        // The setting Wi-Fi positions indoors depend on. Read from the
        // system settings: WifiManager.isScanAlwaysAvailable needs
        // ACCESS_WIFI_STATE, which the app does not hold, and threw.
        val scanning = try {
            when (Settings.Global.getInt(context.contentResolver, "wifi_scan_always_enabled", -1)) {
                1 -> "true"
                0 -> "false"
                else -> "unknown"
            }
        } catch (error: RuntimeException) {
            "unknown (${error.message})"
        }
        lines += "Wi-Fi scanning always on: $scanning"
        val power = context.getSystemService(PowerManager::class.java)
        lines += "Battery use unrestricted: ${power.isIgnoringBatteryOptimizations(context.packageName)}"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            lines += "Exact alarms: ${context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()}"
        }
        val registered = registered(context)
        val fired = firedKeys(context)
        val present = present(context)
        val fences = fences(context)
        lines += "Places (${fences.size}):"
        for (fence in fences) {
            val state = listOfNotNull(
                if (fence.getString("id") in registered) "watched by Android" else "not watched",
                "reminded".takeIf { key(fence) in fired },
                "stay confirmed".takeIf { key(fence) in present },
                notBefore(fence).takeIf { it > 0 }?.let { "counts from ${PlaceLog.time(it)}" },
            )
            lines += "  ${PlaceLog.name(fence)}: ${state.joinToString(", ")}"
        }
        lines += "Checks waiting: ${pendingChecks(context).size}"
        return lines.joinToString("\n", postfix = "\n\n") + PlaceLog.text(context)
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
        PlaceLog.add(context, "reminding of ${PlaceLog.names(triggered)}")
        // Each place reminds once; changing the place arms it again.
        val fired = firedKeys(context) + triggered.map { key(it) }
        prefs(context).edit().putStringSet(KEY_FIRED, fired.toSet()).apply()
        report(context, triggered)
        val held = held(context).apply { triggered.forEach { put(it) } }
        prefs(context).edit().putString(KEY_HELD, held.toString()).apply()
        deliverIfUnlocked(context)
    }

    /**
     * Shows held reminders if the phone is unlocked; otherwise once it is.
     *
     * Unlocking is told to a receiver registered while the process lives
     * (Android delivers USER_PRESENT to no receiver of the manifest). An
     * alarm a minute later covers a process ended meanwhile: RTC, not
     * RTC_WAKEUP, so while the screen is off it waits for the next time the
     * phone wakes anyway, and holding costs nothing. Exact, because Android
     * 12+ stretches inexact windows to 10 minutes.
     */
    fun deliverIfUnlocked(context: Context) {
        val held = held(context)
        if (held.length() == 0) {
            watchUnlock(context, false)
            return
        }
        val power = context.getSystemService(PowerManager::class.java)
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        if (!power.isInteractive || keyguard.isKeyguardLocked) {
            watchUnlock(context, true)
            val alarms = context.getSystemService(AlarmManager::class.java)
            val at = System.currentTimeMillis() + 60_000
            val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
            if (exact) {
                alarms.setExact(AlarmManager.RTC, at, recheckIntent(context))
            } else {
                alarms.set(AlarmManager.RTC, at, recheckIntent(context))
            }
            return
        }
        watchUnlock(context, false)
        context.getSystemService(AlarmManager::class.java).cancel(recheckIntent(context))
        PlaceLog.add(context, "shown: ${held.length()} reminder(s)")
        for (i in 0 until held.length()) notify(context, held.getJSONObject(i))
        prefs(context).edit().remove(KEY_HELD).apply()
    }

    private var unlockReceiver: BroadcastReceiver? = null

    private fun watchUnlock(context: Context, watch: Boolean) {
        val app = context.applicationContext
        val current = unlockReceiver
        if (watch && current == null) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) = deliverIfUnlocked(context)
            }
            val filter = IntentFilter(Intent.ACTION_USER_PRESENT)
            // Not exported: the system's broadcasts still come.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                app.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                app.registerReceiver(receiver, filter)
            }
            unlockReceiver = receiver
        } else if (!watch && current != null) {
            app.unregisterReceiver(current)
            unlockReceiver = null
        }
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
            // CLEAR_TOP: with the app's file picker or share sheet on top,
            // SINGLE_TOP alone would start a second app over it.
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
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
            PlaceLog.add(context, "notifications are not allowed; ${PlaceLog.name(fence)} not shown")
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

    private fun present(context: Context): Set<String> =
        prefs(context).getStringSet(KEY_PRESENT, emptySet())!!.toSet()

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

    private fun retryIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        4,
        Intent(context, GeofenceArmReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

/** Receives arrivals and departures from Play services. */
class GeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) {
            PlaceLog.add(context, "Android reported error ${event.errorCode}")
            // Location was turned off, and Play services dropped every place.
            if (event.errorCode == GeofenceStatusCodes.GEOFENCE_NOT_AVAILABLE) {
                GeofenceReminders.onPlacesLost(context)
            }
            return
        }
        val ids = event.triggeringGeofences?.map { it.requestId } ?: return
        // A fresh fix may take a while; Android gives a receiver a minute.
        val pending = goAsync()
        GeofenceReminders.onTransition(
            context,
            ids,
            event.geofenceTransition,
            event.triggeringLocation,
        ) { pending.finish() }
    }
}

/** Registers places whose time has come, or that failed to register before. */
class GeofenceArmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Kept alive until Play services took the places.
        val pending = goAsync()
        GeofenceReminders.register(context) { pending.finish() }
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

/** Geofences do not survive a reboot or an app update, nor do alarms. */
class GeofenceBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        // Reminders held back when the phone went off show once it is
        // unlocked, not only when the app is next opened.
        GeofenceReminders.deliverIfUnlocked(context)
        GeofenceReminders.register(context, all = true) { pending.finish() }
    }
}
