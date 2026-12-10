package dev.todoapp.todo_app

import android.app.Activity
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
        @Suppress("DEPRECATION")
        activity.startActivityForResult(intent, REQUEST)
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
            activity.contentResolver.openOutputStream(uri, "wt")!!.use(write)
            result.success(true)
        } catch (e: IOException) {
            result.error("write", e.message, null)
        }
        return true
    }

    private companion object {
        const val REQUEST = 4101
    }
}
