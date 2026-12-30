package dev.todoapp.todo_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.util.concurrent.Executors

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
        val uri = data?.data
        val waiting = pending
        if (waiting == null) {
            // The process was ended while the picker was open, and what to
            // write went with it: the picker made an empty file, which goes.
            if (resultCode == Activity.RESULT_OK && uri != null) removeEmpty(uri)
            return true
        }
        val (write, result) = waiting
        pending = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return true
        }
        val resolver = activity.contentResolver
        // Off the main thread: an attachment can be large, and a provider
        // such as Drive may write through the network.
        writer.execute {
            val error = try {
                val out = resolver.openOutputStream(uri, "wt")
                    ?: throw IOException("no stream for $uri")
                out.use(write)
                null
            } catch (e: Exception) {
                // Not only IOException: providers also throw
                // SecurityException, or IllegalArgumentException for a mode
                // they lack. Uncaught, it ended the app and the save never
                // answered.
                e
            }
            main.post {
                if (error == null) result.success(true) else result.error("write", error.message, null)
            }
        }
        return true
    }

    /**
     * Deletes [uri] if it holds nothing. The picker also lets the user
     * pick an existing file to replace, whose content must stay; a size
     * the provider does not tell keeps the file too.
     */
    private fun removeEmpty(uri: android.net.Uri) {
        val resolver = activity.contentResolver
        writer.execute {
            try {
                val size = resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
                    if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null
                }
                if (size == 0L) DocumentsContract.deleteDocument(resolver, uri)
            } catch (e: Exception) {
                // A provider that cannot tell or delete keeps the file.
            }
        }
    }

    private val main = Handler(Looper.getMainLooper())

    private companion object {
        const val REQUEST = 4101

        /** One writer for the process: saves come one at a time anyway. */
        val writer = Executors.newSingleThreadExecutor()
    }
}
