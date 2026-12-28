package dev.todoapp.todo_app

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.Executors

/**
 * The automatic backups in Download/Tasks-Backups, through the media store
 * (counterpart of AndroidBackupFolder in lib/features/backup/backup_folder.dart).
 *
 * The media store needs no permission from Android 10 on, and then shows an
 * app only the files it wrote itself. On top of that, only names of
 * automatic backups pass, so nothing else in Downloads can be read,
 * replaced or deleted from here.
 */
object BackupFiles {
    /** As the media store keeps it, with the slash at the end. */
    private const val FOLDER = "Download/Tasks-Backups/"
    private val NAME = Regex("""Tasks-Backup-\d{4}-\d{2}-\d{2}-\d{6}(-before-restore)?\.json""")

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun attach(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "todo_app/backups").setMethodCallHandler { call, result ->
            if (call.method == "supported") {
                result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                result.error("unsupported", "needs Android 10", null)
                return@setMethodCallHandler
            }
            val name = call.argument<String>("name")
            if (call.method != "list" && (name == null || !NAME.matches(name))) {
                result.error("not-a-backup", "not the name of an automatic backup", null)
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            // The media store reads and writes on disk; never on the main thread.
            worker.execute {
                try {
                    val value: Any? = when (call.method) {
                        "list" -> list(context)
                        "read" -> read(context, name!!)
                        "write" -> write(context, name!!, bytes ?: throw IOException("no bytes"))
                        "delete" -> delete(context, name!!)
                        else -> {
                            main.post { result.notImplemented() }
                            return@execute
                        }
                    }
                    main.post { result.success(value) }
                } catch (e: BackupException) {
                    main.post { result.error(e.code, e.message, null) }
                } catch (e: Exception) {
                    main.post { result.error("io", e.message, null) }
                }
            }
        }
    }

    private class BackupException(val code: String, message: String) : Exception(message)

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun collection(): Uri = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun list(context: Context): List<String> {
        val names = mutableListOf<String>()
        context.contentResolver.query(
            collection(),
            arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
            "${MediaStore.MediaColumns.RELATIVE_PATH} = ?",
            arrayOf(FOLDER),
            null,
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val name = cursor.getString(0) ?: continue
                if (NAME.matches(name)) names.add(name)
            }
        }
        return names
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun find(context: Context, name: String): Uri? {
        context.contentResolver.query(
            collection(),
            arrayOf(MediaStore.MediaColumns._ID),
            "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} = ?",
            arrayOf(FOLDER, name),
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                return Uri.withAppendedPath(collection(), cursor.getLong(0).toString())
            }
        }
        return null
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun read(context: Context, name: String): ByteArray {
        val uri = find(context, name) ?: throw BackupException("not-found", name)
        return context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
            ?: throw IOException("cannot open $name")
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun write(context: Context, name: String, bytes: ByteArray): Any? {
        // A backup is never replaced; the media store would rename it instead.
        if (find(context, name) != null) throw BackupException("already-exists", name)
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, "application/json")
            put(MediaStore.MediaColumns.RELATIVE_PATH, FOLDER)
            // Hidden from other apps until it is complete.
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(collection(), values) ?: throw IOException("cannot create $name")
        try {
            resolver.openOutputStream(uri, "w")?.use { it.write(bytes) } ?: throw IOException("cannot open $name")
            resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        return null
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun delete(context: Context, name: String): Any? {
        val uri = find(context, name) ?: return null
        context.contentResolver.delete(uri, null, null)
        return null
    }
}
