package dev.todoapp.todo_app

import android.app.Application
import android.content.Context
import android.content.res.Configuration
import dev.todoapp.engine_channels.EngineChannelsPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Sets up the channels that change what Android shows outside the app, the
 * home-screen widget and the watched places, and the one for the automatic
 * backups, in every Flutter engine of the process: the app's, a background
 * sync's, and the one a reminder's button runs in, which
 * flutter_local_notifications starts.
 */
class TasksApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        EngineChannelsPlugin.setUp = EngineChannelsPlugin.SetUp(::attach)
    }

    private fun attach(context: Context, messenger: BinaryMessenger) {
        // Counterpart of lib/features/widget/home_widget.dart.
        MethodChannel(messenger, "todo_app/widget").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> {
                    TasksWidget.setSnapshot(context, call.arguments as String)
                    result.success(null)
                }
                // Changes an engine could not write down in time, from a
                // reminder's button or the quick add sheet.
                "completeLater" -> {
                    WidgetTickWorker.enqueue(context, call.arguments as String)
                    result.success(null)
                }
                "addLater" -> {
                    WidgetTickWorker.enqueueAdd(context, call.arguments as String)
                    result.success(null)
                }
                // An engine without a view never learns it from Flutter.
                "isDark" -> {
                    val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                    result.success(night == Configuration.UI_MODE_NIGHT_YES)
                }
                else -> result.notImplemented()
            }
        }
        // Counterpart of GeofenceScheduler in lib/features/reminders/geofences.dart.
        // The app's own engine replaces this one with a handler that can ask
        // for permissions too (MainActivity.kt).
        MethodChannel(messenger, "todo_app/geofences").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> {
                    GeofenceReminders.set(context, call.arguments as String)
                    result.success(null)
                }
                "takeFired" -> result.success(GeofenceReminders.takeFired(context))
                else -> result.notImplemented()
            }
        }
        BackupFiles.attach(context, messenger)
        // An engine waiting for the database asks a background sync to
        // leave the server for its next run (AndroidBackgroundSync.askRunToStop).
        MethodChannel(messenger, "todo_app/runs").setMethodCallHandler { call, result ->
            if (call.method == "stop") {
                BackgroundSync.askToStop()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }
}
