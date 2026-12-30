package dev.todoapp.todo_app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.RemoteViews
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Where a tap on a row of the home-screen widget goes. A widget's list has
 * a single tap template for all its rows, so every tap, open or tick off,
 * starts this activity, which shows nothing (Theme.NoDisplay) and passes on.
 * In a task of its own (manifest), so a tick does not bring the app up.
 */
class WidgetClickActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val taskId = intent.getStringExtra(GeofenceReminders.EXTRA_TASK_ID)
        if (taskId != null) {
            if (intent.hasExtra(RemoteViews.EXTRA_CHECKED)) {
                // A row's check box, from Android 12 on.
                TasksWidget.tick(this, taskId, intent.getBooleanExtra(RemoteViews.EXTRA_CHECKED, true))
            } else if (intent.getBooleanExtra(EXTRA_COMPLETE, false)) {
                TasksWidget.complete(this, taskId)
            } else {
                startActivity(
                    // CLEAR_TOP: see GeofenceReminders.notify.
                    Intent(this, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                        .putExtra(GeofenceReminders.EXTRA_TASK_ID, taskId),
                )
            }
        }
        finish()
    }

    companion object {
        const val EXTRA_COMPLETE = "dev.todoapp.todo_app.COMPLETE"
    }
}

/**
 * Ticks off a task from the widget in a windowless engine at the Dart entry
 * `widgetTickInBackground` (lib/main.dart), which hands the tick to the app
 * if it runs, as a reminder's button does.
 */
class WidgetTickWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val draftId = inputData.getString(KEY_DRAFT)
        val draft = draftId?.let { drafts(applicationContext).getString(it, null) }
            // Queued by 0.26 or earlier, with the draft itself.
            ?: inputData.getString(KEY_ADD)
        val args = draft?.let { listOf("--add", it) }
            ?: inputData.getStringArray(KEY_TASKS)?.toList()
            ?: return Result.success()
        val main = Handler(Looper.getMainLooper())
        val done = CountDownLatch(1)
        var applied = false
        var engine: FlutterEngine? = null
        try {
            // An engine must be created and driven on the main thread.
            main.post {
                try {
                    engine = FlutterEngine(applicationContext).also {
                        start(it, args, done) { applied = it }
                    }
                } catch (error: RuntimeException) {
                    done.countDown()
                }
            }
            // The Dart side gives up after a minute per task; this only
            // catches an engine that never answers.
            done.await(3, TimeUnit.MINUTES)
        } finally {
            main.post { engine?.destroy() }
        }
        // Not applied: the tasks were busy for a minute, most likely with a
        // slow background sync. Android tries again with a growing pause; a
        // day of that means the tick is not coming.
        val over = applied || runAttemptCount >= MAX_ATTEMPTS
        if (over && draftId != null) drafts(applicationContext).edit().remove(draftId).apply()
        return if (over) Result.success() else Result.retry()
    }

    private fun start(
        engine: FlutterEngine,
        args: List<String>,
        done: CountDownLatch,
        answer: (Boolean) -> Unit,
    ) {
        // The same "done" as a background sync's (AndroidBackgroundSync.finish).
        MethodChannel(engine.dartExecutor.binaryMessenger, "todo_app/background")
            .setMethodCallHandler { call, result ->
                if (call.method == "done") {
                    answer(call.arguments as? Boolean ?: true)
                    result.success(null)
                    done.countDown()
                } else {
                    result.notImplemented()
                }
            }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                "widgetTickInBackground",
            ),
            args,
        )
    }

    companion object {
        private const val KEY_TASKS = "tasks"
        private const val KEY_ADD = "add"
        private const val KEY_DRAFT = "draft"

        /** With the default backoff from 30 s, doubling up to 5 h: about a day. */
        private const val MAX_ATTEMPTS = 12

        /**
         * One after the other: each takes the database in turn anyway, and
         * a tap was made just now, so Android runs it right away.
         */
        fun enqueue(context: Context, taskId: String) =
            enqueue(context, Data.Builder().putStringArray(KEY_TASKS, arrayOf(taskId)).build())

        /**
         * A task to add, as QuickAddDraft's JSON. It waits in the app's
         * preferences, and the job only names it: a job's input holds
         * 10 KB at most, which a long note goes beyond, and the job
         * could not be queued at all.
         */
        fun enqueueAdd(context: Context, json: String) {
            val id = UUID.randomUUID().toString()
            drafts(context).edit().putString(id, json).commit()
            enqueue(context, Data.Builder().putString(KEY_DRAFT, id).build())
        }

        private fun drafts(context: Context) =
            context.getSharedPreferences("widget_drafts", Context.MODE_PRIVATE)

        private fun enqueue(context: Context, input: Data) {
            val request = OneTimeWorkRequestBuilder<WidgetTickWorker>()
                .setInputData(input)
                .build()
            WorkManager.getInstance(context)
                .enqueueUniqueWork("widget-tick", ExistingWorkPolicy.APPEND_OR_REPLACE, request)
        }
    }
}

/**
 * The "+" of the home-screen widget: the app's quick add sheet over the
 * home screen, in an engine of its own at the Dart entry `widgetQuickAdd`
 * (lib/main.dart). Its window is transparent and in a task of its own, so
 * the app does not come up behind it.
 */
class QuickAddActivity : FlutterActivity() {
    /** Whether the window has come in; the sheet waits for it. */
    private var entered = false
    private var windowChannel: MethodChannel? = null

    override fun getDartEntrypointFunctionName(): String = "widgetQuickAdd"

    // Counterpart of quickAddWindowEntered in lib/features/widget/widget_quick_add.dart.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        windowChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "todo_app/quick_add").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "entered") result.success(entered) else result.notImplemented()
            }
        }
    }

    // From Android 12 on, the animation between tasks is the system's
    // whatever the app asks for (overridePendingTransition), and this window
    // is a task of its own. The sheet opens only after it, so its backdrop
    // fades in place rather than moving with the window, and the keyboard
    // is not asked for while the window is still coming in.
    override fun onEnterAnimationComplete() {
        super.onEnterAnimationComplete()
        entered = true
        windowChannel?.invokeMethod("entered", null)
    }

    override fun getDartEntrypointArgs(): List<String> =
        listOf(intent.getStringExtra(EXTRA_SOURCE) ?: "")

    override fun getBackgroundMode(): FlutterActivityLaunchConfigs.BackgroundMode =
        FlutterActivityLaunchConfigs.BackgroundMode.transparent

    companion object {
        /** The widget's list or smart list, as in its snapshot ("list:…"). */
        const val EXTRA_SOURCE = "dev.todoapp.todo_app.SOURCE"
    }
}
