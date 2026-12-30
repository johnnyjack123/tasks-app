package dev.todoapp.todo_app

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Syncs with Nextcloud while the app is closed. WorkManager hands
 * [SyncWorker] to Android's job scheduler, which runs it about every 15
 * minutes while a network is up, batched with other apps' jobs and deferred
 * while the phone sleeps (Doze), so nothing stays resident in between.
 *
 * A run starts a windowless Flutter engine at the Dart entrypoint
 * `backgroundSync` (lib/main.dart). The app and a run must never have the
 * database open at the same time, since both keep the tasks in memory and
 * would overwrite each other. While the app's engine lives, even stopped in
 * the background, the run asks the app to sync instead ("sync"): only a job
 * gets the network in Doze and keeps a cached process from being frozen,
 * so the app's own timer cannot be relied on there. The app waits for a
 * run under way before it opens the database ("awaitIdle"), and asks it to
 * wind up early ("stop"), so the splash does not stay for minutes.
 */
object BackgroundSync {
    private const val WORK_NAME = "sync"
    private const val CHANNEL = "todo_app/background"

    private val lock = Any()

    /** The app's channel while its engine lives. */
    private var app: MethodChannel? = null
    private var appMessenger: BinaryMessenger? = null

    /**
     * Runs under way. More than one can be: the widget's run at the turn
     * of the day is a job of its own beside the periodic one, and Android
     * may start both in the same window.
     */
    private var runs = 0

    /** The channels of the runs under way, to ask them to wind up. */
    private val runChannels = mutableListOf<MethodChannel>()
    private val waiting = mutableListOf<MethodChannel.Result>()

    /** The app's engine starts; counterpart of AndroidBackgroundSync in Dart. */
    fun attachApp(context: Context, messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, CHANNEL)
        synchronized(lock) {
            app = channel
            appMessenger = messenger
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "awaitIdle" -> {
                    val stop = synchronized(lock) {
                        if (runs > 0) waiting.add(result) else result.success(null)
                        runChannels.toList()
                    }
                    // On the main thread, as every channel call is.
                    stop.forEach { it.invokeMethod("stop", null) }
                }
                "schedule" -> {
                    schedule(context, call.arguments as? Boolean ?: false)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** The engine of [messenger] goes; another app engine may have come since. */
    fun detachApp(messenger: BinaryMessenger) {
        synchronized(lock) {
            if (appMessenger !== messenger) return
            app = null
            appMessenger = null
        }
    }

    private fun schedule(context: Context, enabled: Boolean) {
        val work = WorkManager.getInstance(context)
        if (!enabled) {
            work.cancelUniqueWork(WORK_NAME)
            return
        }
        // 15 minutes is the shortest period Android allows.
        val request = PeriodicWorkRequestBuilder<SyncWorker>(15, TimeUnit.MINUTES)
            .setConstraints(
                Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build(),
            )
            .build()
        // KEEP: scheduling again on every app start must not push the next
        // run back by another period.
        work.enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    /**
     * The app's channel while it is open, for the run to ask the app to
     * sync; otherwise null, and the run may start.
     */
    internal fun begin(): MethodChannel? = synchronized(lock) {
        val open = app
        if (open == null) runs++
        open
    }

    /** Asks the runs under way to skip what is left of them; on the main thread. */
    fun askToStop() {
        synchronized(lock) { runChannels.toList() }.forEach { it.invokeMethod("stop", null) }
    }

    /** A started run listens on [channel]. */
    internal fun started(channel: MethodChannel) {
        synchronized(lock) { runChannels.add(channel) }
    }

    /**
     * A run that [begin] let start is over; [channel] is the one it
     * [started] with, if it got that far. Whoever waits for the database
     * goes on once the last run is over, not the first.
     */
    internal fun end(channel: MethodChannel?) {
        val released = synchronized(lock) {
            channel?.let { runChannels.remove(it) }
            runs = maxOf(0, runs - 1)
            if (runs > 0) emptyList() else waiting.toList().also { waiting.clear() }
        }
        if (released.isNotEmpty()) {
            Handler(Looper.getMainLooper()).post { released.forEach { it.success(null) } }
        }
    }
}

class SyncWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val main = Handler(Looper.getMainLooper())
        BackgroundSync.begin()?.let { app ->
            syncInApp(main, app)
            return Result.success()
        }
        val done = CountDownLatch(1)
        var engine: FlutterEngine? = null
        var channel: MethodChannel? = null
        try {
            // An engine must be created and driven on the main thread.
            main.post {
                try {
                    engine = FlutterEngine(applicationContext).also { channel = start(it, done) }
                } catch (error: RuntimeException) {
                    done.countDown()
                }
            }
            // The Dart side gives up after two minutes per step; this only
            // catches an engine that never answers.
            done.await(5, TimeUnit.MINUTES)
        } finally {
            main.post {
                engine?.destroy()
                BackgroundSync.end(channel)
            }
        }
        // Offline or refused runs wait for the next period rather than
        // retrying with backoff: the next one comes soon enough.
        return Result.success()
    }

    companion object {
        /**
         * A run as soon as Android allows, without waiting for the network:
         * at the turn of the day the widget's "Today" and due labels change,
         * and a daily backup may be due, with or without an account.
         */
        fun runSoon(context: Context) {
            WorkManager.getInstance(context).enqueueUniqueWork(
                "day",
                ExistingWorkPolicy.KEEP,
                OneTimeWorkRequestBuilder<SyncWorker>().build(),
            )
        }
    }

    /**
     * The app syncs, while this job keeps the process awake and online; it
     * answers once done. An engine destroyed meanwhile never answers, which
     * the wait outlasts.
     */
    private fun syncInApp(main: Handler, app: MethodChannel) {
        val done = CountDownLatch(1)
        main.post {
            app.invokeMethod("sync", null, object : MethodChannel.Result {
                override fun success(result: Any?) = done.countDown()
                override fun error(code: String, message: String?, details: Any?) = done.countDown()
                override fun notImplemented() = done.countDown()
            })
        }
        done.await(4, TimeUnit.MINUTES)
    }

    private fun start(engine: FlutterEngine, done: CountDownLatch): MethodChannel {
        val messenger = engine.dartExecutor.binaryMessenger
        SecretBox.register(messenger)
        val channel = MethodChannel(messenger, "todo_app/background")
        channel.setMethodCallHandler { call, result ->
            if (call.method == "done") {
                result.success(null)
                done.countDown()
            } else {
                result.notImplemented()
            }
        }
        BackgroundSync.started(channel)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                "backgroundSync",
            ),
        )
        return channel
    }
}
