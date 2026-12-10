#ifndef RUNNER_FILE_DRAG_H_
#define RUNNER_FILE_DRAG_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <ole2.h>
#include <windows.h>

#include <memory>

// Files dragged between Explorer and the Flutter view, over the channel
// "todo_app/file_drag":
//  - to Dart: enter/over {x, y}, leave, drop {x, y, paths}; x and y in
//    logical pixels of the view, so Dart can hit-test its widgets;
//  - from Dart: setEnabled(bool) accepts drops or not (off at first);
//    startDrag {paths} drags local files out to Explorer and answers
//    whether they were dropped somewhere.
//
// Flutter's Windows embedder has neither direction built in
// (flutter/flutter#30719).
class FileDrag {
 public:
  FileDrag(HWND view, flutter::BinaryMessenger* messenger);
  ~FileDrag();

  FileDrag(const FileDrag&) = delete;
  FileDrag& operator=(const FileDrag&) = delete;

 private:
  class DropTarget;

  void StartDrag(const flutter::EncodableValue* arguments,
                 std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                     result);

  HWND view_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  DropTarget* target_ = nullptr;
};

#endif  // RUNNER_FILE_DRAG_H_
