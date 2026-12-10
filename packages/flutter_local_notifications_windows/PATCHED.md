# Patched copy of flutter_local_notifications_windows 4.0.1

Used through `dependency_overrides` in the app's `pubspec.yaml`.

The only change: `src/plugin.cpp` no longer includes `<atlbase.h>` and
converts strings with `WideCharToMultiByte` instead of ATL's `CW2A`. ATL
links `atls.lib`, which Visual Studio does not install for ARM64 by default
("C++ ATL for latest build tools (ARM64)"), so the plugin did not build for
Windows on ARM.

Drop this copy and the override once upstream builds without ATL.
