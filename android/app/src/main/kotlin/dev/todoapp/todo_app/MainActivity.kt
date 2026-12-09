package dev.todoapp.todo_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Counterpart of AndroidKeystoreCipher in lib/platform/secret_cipher.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "todo_app/secrets")
            .setMethodCallHandler { call, result ->
                val text = call.arguments as? String
                when {
                    text == null -> result.error("argument", "expected a string", null)
                    call.method == "seal" -> result.success(SecretBox.seal(text))
                    call.method == "open" -> result.success(SecretBox.open(text))
                    else -> result.notImplemented()
                }
            }
    }
}
