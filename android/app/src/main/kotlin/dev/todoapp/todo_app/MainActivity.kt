package dev.todoapp.todo_app

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val documents = DocumentSaver(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        // Counterpart of AndroidKeystoreCipher in lib/platform/secret_cipher.dart.
        MethodChannel(messenger, "todo_app/secrets").setMethodCallHandler { call, result ->
            val text = call.arguments as? String
            when {
                text == null -> result.error("argument", "expected a string", null)
                call.method == "seal" -> result.success(SecretBox.seal(text))
                call.method == "open" -> result.success(SecretBox.open(text))
                else -> result.notImplemented()
            }
        }
        // Counterpart of FileDialogs in lib/platform/file_dialogs.dart.
        MethodChannel(messenger, "todo_app/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "saveDocument" -> documents.save(
                    name = call.argument<String>("name") ?: "file",
                    mimeType = call.argument<String>("mimeType") ?: "application/octet-stream",
                    bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0),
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
    }

    @Deprecated("FlutterActivity still delivers results this way")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!documents.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }
}
