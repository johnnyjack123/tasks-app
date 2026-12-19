#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "file_drag.h"
#include "location.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Reports moves and resizes of any kind (dragging, snapping, another
  // monitor) to Dart; window_manager only reports drags. The wallpaper
  // backdrop needs them to show the part of the wallpaper behind the window.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_events_;

  std::unique_ptr<FileDrag> file_drag_;
  std::unique_ptr<Location> location_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
