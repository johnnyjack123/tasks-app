package dev.todoapp.todo_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.OutputStream

/**
 * Lets the user choose where a file goes with the system's document picker
 * (ACTION_CREATE_DOCUMENT), which also reaches Drive, Nextcloud and other
 * storage apps, then writes it there.
 */
class DocumentSaver(private val activity: Activity) {
    private var pending: Pair<(OutputStream) -> Unit, MethodChannel.Result>? = null

    fun save(name: String, mimeType: String, bytes: ByteArray, result: MethodChannel.Result) =
        start(name, mimeType, result) { it.write(bytes) }

    /** Like [save], streaming from [path]: attachments can be large. */
    fun saveFile(name: String, mimeType: String, path: String, result: MethodChannel.Result) =
        start(name, mimeType, result) { out -> File(path).inputStream().use { it.copyTo(out) } }

    private fun start(
        name: String,
        mimeType: String,
        result: MethodChannel.Result,
        write: (OutputStream) -> Unit,
    ) {
        if (pending != null) {
            result.error("busy", "a save dialog is already open", null)
            return
        }
        pending = write to result
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mimeType)
            .putExtra(Intent.EXTRA_TITLE, name)
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST)
        } catch (e: ActivityNotFoundException) {
            // No documents app (some stripped-down phones): say so, and
            // let the next save try again instead of staying "busy".
            pending = null
            result.error("no-picker", e.message, null)
        }
    }

    /** False for results that belong to someone else. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val (write, result) = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return true
        }
        try {
            val out = activity.contentResolver.openOutputStream(uri, "wt")
                ?: throw IOException("no stream for $uri")
            out.use(write)
            result.success(true)
        } catch (e: Exception) {
            // Not only IOException: providers also throw SecurityException,
            // or IllegalArgumentException for a mode they lack. Uncaught,
            // it ended the app here and the save never answered.
            result.error("write", e.message, null)
        }
        return true
    }

    private companion object {
        const val REQUEST = 4101
    }
}
