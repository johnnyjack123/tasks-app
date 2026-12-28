package dev.todoapp.todo_app

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val documents = DocumentSaver(this)
    private val files = FileOpener(this)
    private var links: MethodChannel? = null
    private var locationRequest: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        SecretBox.register(messenger)
        BackgroundSync.attachApp(applicationContext, messenger)
        // Counterpart of FileDialogs in lib/platform/file_dialogs.dart.
        MethodChannel(messenger, "todo_app/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "saveDocument" -> documents.save(
                    name = call.argument<String>("name") ?: "file",
                    mimeType = call.argument<String>("mimeType") ?: "application/octet-stream",
                    bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0),
                    result = result,
                )
                "saveFile" -> documents.saveFile(
                    name = call.argument<String>("name") ?: "file",
                    mimeType = call.argument<String>("mimeType") ?: "application/octet-stream",
                    path = call.argument<String>("path")!!,
                    result = result,
                )
                "openFile" -> files.open(
                    path = call.argument<String>("path")!!,
                    mimeType = call.argument<String>("mimeType"),
                    result = result,
                )
                "openUrl" -> {
                    val url = call.arguments as? String
                    if (url == null) {
                        result.error("argument", "expected a URL", null)
                    } else {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Counterpart of GeofenceScheduler in lib/features/reminders/geofences.dart,
        // instead of the smaller one every engine has (TasksApplication.kt).
        MethodChannel(messenger, "todo_app/geofences").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> {
                    GeofenceReminders.set(this, call.arguments as String)
                    result.success(null)
                }
                "takeFired" -> result.success(GeofenceReminders.takeFired(this))
                "placeLog" -> result.success(GeofenceReminders.logReport(this))
                "hasPermission" -> result.success(GeofenceReminders.hasPermission(this))
                "requestPermission" -> requestLocation(result)
                "currentPosition" -> PlaceLookup.current(this) { result.success(it) }
                "search" -> PlaceLookup.search(this, call.arguments as String) { result.success(it) }
                "address" -> PlaceLookup.address(
                    this,
                    call.argument<Double>("latitude")!!,
                    call.argument<Double>("longitude")!!,
                ) { result.success(it) }
                else -> result.notImplemented()
            }
        }
        // Tasks opened from the widget or a location reminder; counterpart of
        // TaskLinkChannel in lib/platform/task_link_channel.dart.
        links = MethodChannel(messenger, "todo_app/links").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "initial") result.success(takeTaskId(intent)) else result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        BackgroundSync.detachApp(flutterEngine.dartExecutor.binaryMessenger)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeTaskId(intent)?.let { links?.invokeMethod("open", it) }
    }

    override fun onResume() {
        super.onResume()
        // The phone is in use: reminders held back while it was locked can
        // show now.
        GeofenceReminders.deliverIfUnlocked(this)
        // Location access given in the system's settings, or location
        // switched back on after failed attempts whose retry waits up to
        // 12 hours: the places go to Android now. Adds only what Android
        // lacks, so a resume with nothing missing costs no Play services
        // call; with location off it would only fail and wait longer.
        if (GeofenceReminders.hasPermission(this) && GeofenceReminders.locationOn(this)) {
            GeofenceReminders.register(this)
        }
    }

    /** The task an intent asks to open, once: a rotation must not reopen it. */
    private fun takeTaskId(intent: Intent?): String? {
        val id = intent?.getStringExtra(GeofenceReminders.EXTRA_TASK_ID) ?: return null
        intent.removeExtra(GeofenceReminders.EXTRA_TASK_ID)
        return id
    }

    /**
     * Location access in the two steps Android requires: while in use first,
     * then "all the time", which Android 11+ grants only in its settings.
     */
    private fun requestLocation(result: MethodChannel.Result) {
        if (GeofenceReminders.hasPermission(this)) {
            result.success(true)
            GeofenceReminders.register(this)
            return
        }
        locationRequest?.success(false)
        locationRequest = result
        if (!GeofenceReminders.hasForegroundPermission(this)) {
            requestPermissions(
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
                REQUEST_LOCATION,
            )
        } else {
            requestBackgroundLocation()
        }
    }

    private fun requestBackgroundLocation() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            requestPermissions(arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION), REQUEST_BACKGROUND)
        } else {
            finishLocationRequest()
        }
    }

    private fun finishLocationRequest() {
        val granted = GeofenceReminders.hasPermission(this)
        locationRequest?.success(granted)
        locationRequest = null
        if (granted) GeofenceReminders.register(this)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            REQUEST_LOCATION ->
                if (GeofenceReminders.hasForegroundPermission(this)) requestBackgroundLocation()
                else finishLocationRequest()
            REQUEST_BACKGROUND -> finishLocationRequest()
        }
    }

    @Deprecated("FlutterActivity still delivers results this way")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!documents.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    private companion object {
        const val REQUEST_LOCATION = 41
        const val REQUEST_BACKGROUND = 42
    }
}
