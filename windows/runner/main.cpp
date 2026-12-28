#include <flutter/dart_project.h>
#include <flutter/flutter_engine.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <string>

#include "flutter_window.h"
#include "location.h"
#include "utils.h"

namespace {

// Held by the app for its whole run: a second launch focuses the first
// window instead of opening the same database twice.
constexpr wchar_t kAppMutex[] = L"Local\\dev.todoapp.tasks.app";

// Held by whoever has the database open. The app keeps its tasks in memory
// and writes them back, so a background sync must never run beside it.
constexpr wchar_t kDataMutex[] = L"Local\\dev.todoapp.tasks.data";

// Task Scheduler starts the app with this to sync once without a window.
constexpr char kBackgroundSyncFlag[] = "--background-sync";

// A background sync that takes longer has hung; the next one starts fresh.
constexpr UINT kBackgroundSyncLimitMs = 3 * 60 * 1000;

// The COM class a clicked reminder toast activates; the same GUID as in
// lib/platform/notifications.dart.
constexpr wchar_t kToastActivatorKey[] =
    L"Software\\Classes\\CLSID\\{6f0f4c4b-3d5e-4a8f-9b0e-2c1d7a5e8b91}"
    L"\\LocalServer32";

// Lets Windows start this executable when a reminder is clicked while the
// app is closed. flutter_local_notifications only registers the class while
// the app runs. Written on every start, so it follows the app when it
// moves (an update, or a development build).
void RegisterToastActivator() {
  wchar_t path[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (length == 0 || length == MAX_PATH) return;
  const std::wstring command = L"\"" + std::wstring(path, length) + L"\"";
  ::RegSetKeyValueW(HKEY_CURRENT_USER, kToastActivatorKey, nullptr, REG_SZ,
                    command.c_str(),
                    static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
}

bool TakeMutex(HANDLE mutex, DWORD timeout_ms) {
  const DWORD result = ::WaitForSingleObject(mutex, timeout_ms);
  // Abandoned: the previous owner crashed; the database is still fine
  // (SQLite's journal rolls back what it left half-written).
  return result == WAIT_OBJECT_0 || result == WAIT_ABANDONED;
}

void FocusRunningInstance() {
  // Every Flutter app shares the class name; the title tells ours apart.
  HWND window = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Tasks");
  if (!window) return;
  if (::IsIconic(window)) ::ShowWindow(window, SW_RESTORE);
  ::SetForegroundWindow(window);
}

// Waits for a running instance that has not shown its window. Started for the
// button of a reminder it never will: it ticks the task off and ends (lib/
// main.dart), and this launch then takes its place. Returns whether it does.
bool TakeOverFromHiddenInstance(HANDLE app) {
  for (int waited_ms = 0; waited_ms < 20 * 1000; waited_ms += 100) {
    HWND window = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Tasks");
    if (window && ::IsWindowVisible(window)) return false;
    if (TakeMutex(app, 100)) return true;
  }
  return false;
}

// Whether the app runs or is starting. Access denied means it exists, held
// by an app run as administrator.
bool AppRuns() {
  HANDLE app = ::OpenMutexW(SYNCHRONIZE, FALSE, kAppMutex);
  if (!app) return ::GetLastError() == ERROR_ACCESS_DENIED;
  ::CloseHandle(app);
  return true;
}

// Runs the Dart entrypoint `backgroundSync` in a windowless engine. The
// Dart side ends the process when done, so nothing stays in memory between
// runs.
int RunBackgroundSync() {
  // The app syncs by itself, and must be the only one with the tasks open.
  if (AppRuns()) return EXIT_SUCCESS;
  HANDLE data = ::CreateMutexW(nullptr, FALSE, kDataMutex);
  if (!data || !TakeMutex(data, 0)) return EXIT_SUCCESS;

  // The location channel answers on this thread through COM.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  flutter::FlutterEngine engine(project);
  // No plugins: their native halves expect a window. The Dart code of the
  // background sync uses FFI, and the location to check places by.
  if (!engine.Run("backgroundSync")) {
    return EXIT_FAILURE;
  }
  Location location(engine.messenger());

  const ULONGLONG deadline = ::GetTickCount64() + kBackgroundSyncLimitMs;
  ::MSG msg;
  for (;;) {
    // Gives way to the app as it starts, which waits for the database, and
    // the user for it. Ending here is no worse than a crash: SQLite's
    // journal rolls back a write cut short, and the next sync redoes what
    // the server did not confirm.
    if (AppRuns() || ::GetTickCount64() >= deadline) return EXIT_FAILURE;
    ::MsgWaitForMultipleObjects(0, nullptr, FALSE, 250, QS_ALLINPUT);
    while (::PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
      if (msg.message == WM_QUIT) return static_cast<int>(msg.wParam);
      ::TranslateMessage(&msg);
      ::DispatchMessageW(&msg);
    }
  }
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  if (std::find(command_line_arguments.begin(), command_line_arguments.end(),
                kBackgroundSyncFlag) != command_line_arguments.end()) {
    return RunBackgroundSync();
  }

  HANDLE app = ::CreateMutexW(nullptr, TRUE, kAppMutex);
  const DWORD app_error = ::GetLastError();
  // Access denied: the app runs as administrator, out of this one's reach.
  if (!app && app_error == ERROR_ACCESS_DENIED) {
    FocusRunningInstance();
    return EXIT_SUCCESS;
  }
  if (app && app_error == ERROR_ALREADY_EXISTS &&
      !TakeOverFromHiddenInstance(app)) {
    FocusRunningInstance();
    return EXIT_SUCCESS;
  }
  RegisterToastActivator();

  // A background sync stops once it sees the app mutex (RunBackgroundSync).
  // Never load the tasks beside it: both keep them in memory and write them
  // back. The limit only outlasts a run that hangs past its own.
  HANDLE data = ::CreateMutexW(nullptr, FALSE, kDataMutex);
  if (data) TakeMutex(data, kBackgroundSyncLimitMs + 30 * 1000);

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // COM for the library and plugins, plus OLE drag and drop (file_drag.cpp);
  // OleInitialize includes CoInitializeEx(COINIT_APARTMENTTHREADED).
  ::OleInitialize(nullptr);

  flutter::DartProject project(L"data");

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1100, 720);
  if (!window.Create(L"Tasks", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::OleUninitialize();
  return EXIT_SUCCESS;
}
