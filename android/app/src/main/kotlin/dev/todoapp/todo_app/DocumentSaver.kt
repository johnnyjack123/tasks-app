package dev.todoapp.todo_app

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

/**
 * Lets the user choose where a file goes with the system's document picker
 * (ACTION_CREATE_DOCUMENT), which also reaches Drive, Nextcloud and other
 * storage apps, then writes it there.
 */
class DocumentSaver(private val activity: Activity) {
    private var pending: Pair<ByteArray, MethodChannel.Result>? = null

    fun save(name: String, mimeType: String, bytes: ByteArray, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "a save dialog is already open", null)
            return
        }
        pending = bytes to result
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
        val (bytes, result) = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return true
        }
        try {
            activity.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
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
