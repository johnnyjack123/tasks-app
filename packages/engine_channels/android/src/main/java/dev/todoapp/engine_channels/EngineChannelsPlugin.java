package dev.todoapp.engine_channels;

import android.content.Context;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.BinaryMessenger;

/**
 * Lets the app set up platform channels in every Flutter engine of its
 * process, also in those it does not create itself.
 *
 * <p>The button of a reminder runs in an engine flutter_local_notifications
 * starts. The app cannot reach that one, but Flutter registers all plugins
 * with each new engine, so this one passes every engine on to {@link #setUp}.
 *
 * <p>In Java, so it builds whether or not the app's Gradle setup has Kotlin
 * built in.
 */
public final class EngineChannelsPlugin implements FlutterPlugin {
  /** Set by the app before any engine starts (TasksApplication.kt). */
  public interface SetUp {
    void attach(@NonNull Context context, @NonNull BinaryMessenger messenger);
  }

  @Nullable public static SetUp setUp;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    final SetUp setUp = EngineChannelsPlugin.setUp;
    if (setUp != null) {
      setUp.attach(binding.getApplicationContext(), binding.getBinaryMessenger());
    }
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {}
}
