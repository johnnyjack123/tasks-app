package dev.todoapp.todo_app

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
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
 * would overwrite each other: a run is skipped while the app's engine lives
 * (it syncs by itself then), and the app waits for a running one before it
 * opens the database ("awaitIdle").
 */
object BackgroundSync {
    private const val WORK_NAME = "sync"
    private const val CHANNEL = "todo_app/background"

    private val lock = Any()
    private var appOpen = false
    private var running = false
    private val waiting = mutableListOf<MethodChannel.Result>()

    /** The app's engine starts; counterpart of BackgroundSyncGate in Dart. */
    fun attachApp(context: Context, messenger: BinaryMessenger) {
        synchronized(lock) { appOpen = true }
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "awaitIdle" -> synchronized(lock) {
                    if (running) waiting.add(result) else result.success(null)
                }
                "schedule" -> {
                    schedule(context, call.arguments as? Boolean ?: false)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun detachApp() {
        synchronized(lock) { appOpen = false }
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

    /** False while the app is open. */
    internal fun begin(): Boolean = synchronized(lock) {
        if (appOpen) return false
        running = true
        true
    }

    internal fun end() {
        val released = synchronized(lock) {
            running = false
            waiting.toList().also { waiting.clear() }
        }
        if (released.isNotEmpty()) {
            Handler(Looper.getMainLooper()).post { released.forEach { it.success(null) } }
        }
    }
}

class SyncWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        if (!BackgroundSync.begin()) return Result.success()
        val main = Handler(Looper.getMainLooper())
        val done = CountDownLatch(1)
        var engine: FlutterEngine? = null
        try {
            // An engine must be created and driven on the main thread.
            main.post {
                try {
                    engine = FlutterEngine(applicationContext).also { start(it, done) }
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
                BackgroundSync.end()
            }
        }
        // Offline or refused runs wait for the next period rather than
        // retrying with backoff: the next one comes soon enough.
        return Result.success()
    }

    private fun start(engine: FlutterEngine, done: CountDownLatch) {
        val messenger = engine.dartExecutor.binaryMessenger
        SecretBox.register(messenger)
        // Only "set": a run updates the watched places, it never asks for
        // permissions.
        MethodChannel(messenger, "todo_app/geofences").setMethodCallHandler { call, result ->
            if (call.method == "set") {
                GeofenceReminders.set(applicationContext, call.arguments as String)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "todo_app/background").setMethodCallHandler { call, result ->
            if (call.method == "done") {
                result.success(null)
                done.countDown()
            } else {
                result.notImplemented()
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                "backgroundSync",
            ),
        )
    }
}
