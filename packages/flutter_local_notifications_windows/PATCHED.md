# Patched copy of flutter_local_notifications_windows 4.0.1

Used through `dependency_overrides` in the app's `pubspec.yaml`.

The changes:

- `src/plugin.cpp` no longer includes `<atlbase.h>` and converts strings
  with `WideCharToMultiByte` instead of ATL's `CW2A`. ATL links
  `atls.lib`, which Visual Studio does not install for ARM64 by default
  ("C++ ATL for latest build tools (ARM64)"), so the plugin did not build
  for Windows on ARM.
- `src/ffi_api.cpp` `cancelNotification` removes a toast already shown
  also without package identity (`History().Remove(tag, "", aumid)`);
  upstream removed only scheduled ones then, and reminders of completed
  tasks stayed in the Action Center.
- `initialize` without `onDidReceiveNotificationResponse` passes no
  callback, and `RegisterCallback` in `src/plugin.cpp` then registers no
  COM class object. The app's background run sends reminders but takes no
  clicks: upstream it took them while it ran and dropped them.

Drop this copy and the override once upstream has all of these.
