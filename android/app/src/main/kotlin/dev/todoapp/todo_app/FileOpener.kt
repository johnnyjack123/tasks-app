package dev.todoapp.todo_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Opens a task's file in another app. Android forbids handing out file
 * paths, so the file goes out as a content URI with read access granted to
 * the viewer only (FileProvider, see res/xml/file_paths.xml).
 */
class FileOpener(private val activity: Activity) {
    fun open(path: String, mimeType: String?, result: MethodChannel.Result) {
        val uri = try {
            FileProvider.getUriForFile(activity, "${activity.packageName}.files", File(path))
        } catch (e: IllegalArgumentException) {
            result.error("path", "not a shareable file: $path", null)
            return
        }
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, mimeType ?: activity.contentResolver.getType(uri) ?: "*/*")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            activity.startActivity(Intent.createChooser(intent, null))
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.success(false)
        }
    }
}
