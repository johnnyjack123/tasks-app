#include "file_drag.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <windowsx.h>

#include <string>
#include <vector>

#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

std::wstring Widen(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int length = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                           static_cast<int>(utf8.size()),
                                           nullptr, 0);
  std::wstring wide(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        wide.data(), length);
  return wide;
}

// The point in logical pixels of the view, as Flutter's widgets see it.
EncodableMap Position(HWND view, POINTL screen) {
  POINT point{screen.x, screen.y};
  ::ScreenToClient(view, &point);
  const double scale = ::GetDpiForWindow(view) / 96.0;
  return EncodableMap{
      {EncodableValue("x"), EncodableValue(point.x / scale)},
      {EncodableValue("y"), EncodableValue(point.y / scale)},
  };
}

std::vector<std::string> DroppedPaths(IDataObject* data) {
  std::vector<std::string> paths;
  FORMATETC format{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM medium{};
  if (FAILED(data->GetData(&format, &medium))) return paths;
  auto drop = static_cast<HDROP>(::GlobalLock(medium.hGlobal));
  if (drop) {
    const UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
    for (UINT i = 0; i < count; ++i) {
      const UINT length = ::DragQueryFileW(drop, i, nullptr, 0);
      std::wstring path(length + 1, L'\0');
      ::DragQueryFileW(drop, i, path.data(), length + 1);
      path.resize(length);
      paths.push_back(Utf8FromUtf16(path.c_str()));
    }
    ::GlobalUnlock(medium.hGlobal);
  }
  ::ReleaseStgMedium(&medium);
  return paths;
}

bool HasFiles(IDataObject* data) {
  FORMATETC format{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  return data && SUCCEEDED(data->QueryGetData(&format));
}

}  // namespace

class FileDrag::DropTarget : public IDropTarget {
 public:
  DropTarget(HWND view,
             flutter::MethodChannel<flutter::EncodableValue>* channel)
      : view_(view), channel_(channel) {}

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid,
                                           void** object) override {
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *object = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *object = nullptr;
    return E_NOINTERFACE;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return ++references_; }
  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG left = --references_;
    if (left == 0) delete this;
    return left;
  }

  // Until Dart listens, files dragged over the window get the "no drop"
  // cursor instead of promising a drop that does nothing.
  void set_enabled(bool enabled) { enabled_ = enabled; }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD,
                                      POINTL point, DWORD* effect) override {
    active_ = enabled_ && HasFiles(data);
    *effect = active_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    if (active_) Send("enter", Position(view_, point));
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL point,
                                     DWORD* effect) override {
    *effect = active_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    if (active_) Send("over", Position(view_, point));
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    if (active_) Send("leave", EncodableMap{});
    active_ = false;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD, POINTL point,
                                 DWORD* effect) override {
    if (!active_) {
      *effect = DROPEFFECT_NONE;
      return S_OK;
    }
    active_ = false;
    EncodableList paths;
    for (const auto& path : DroppedPaths(data)) {
      paths.emplace_back(path);
    }
    EncodableMap arguments = Position(view_, point);
    arguments[EncodableValue("paths")] = EncodableValue(paths);
    Send("drop", arguments);
    *effect = DROPEFFECT_COPY;
    return S_OK;
  }

 private:
  void Send(const char* method, EncodableMap arguments) {
    channel_->InvokeMethod(
        method, std::make_unique<EncodableValue>(std::move(arguments)));
  }

  HWND view_;
  flutter::MethodChannel<flutter::EncodableValue>* channel_;
  ULONG references_ = 1;
  bool enabled_ = false;
  bool active_ = false;
};

FileDrag::FileDrag(HWND view, flutter::BinaryMessenger* messenger)
    : view_(view),
      channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "todo_app/file_drag",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "startDrag") {
      StartDrag(call.arguments(), std::move(result));
    } else if (call.method_name() == "open") {
      // Opens a task's file with its default app (lib/platform/open_url.dart).
      const auto* path = std::get_if<std::string>(call.arguments());
      if (!path) {
        result->Error("bad-arguments", "open needs a path");
        return;
      }
      const auto code = reinterpret_cast<INT_PTR>(::ShellExecuteW(
          view_, L"open", Widen(*path).c_str(), nullptr, nullptr,
          SW_SHOWNORMAL));
      result->Success(EncodableValue(code > 32));
    } else if (call.method_name() == "setEnabled") {
      const auto* enabled = std::get_if<bool>(call.arguments());
      target_->set_enabled(enabled && *enabled);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  target_ = new DropTarget(view_, channel_.get());
  // Needs OLE on this thread (OleInitialize in main.cpp).
  ::RegisterDragDrop(view_, target_);
}

FileDrag::~FileDrag() {
  ::RevokeDragDrop(view_);
  target_->Release();
  channel_->SetMethodCallHandler(nullptr);
}

void FileDrag::StartDrag(
    const EncodableValue* arguments,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const auto* map = std::get_if<EncodableMap>(arguments);
  const EncodableList* paths = nullptr;
  if (map) {
    auto entry = map->find(EncodableValue("paths"));
    if (entry != map->end()) paths = std::get_if<EncodableList>(&entry->second);
  }
  if (!paths || paths->empty()) {
    result->Error("bad-arguments", "startDrag needs a list of paths");
    return;
  }

  std::vector<PIDLIST_ABSOLUTE> items;
  for (const auto& value : *paths) {
    const auto* path = std::get_if<std::string>(&value);
    PIDLIST_ABSOLUTE item = nullptr;
    if (path && SUCCEEDED(::SHParseDisplayName(Widen(*path).c_str(), nullptr,
                                               &item, 0, nullptr))) {
      items.push_back(item);
    }
  }
  IShellItemArray* array = nullptr;
  IDataObject* data = nullptr;
  HRESULT hr = items.empty()
                   ? E_INVALIDARG
                   : ::SHCreateShellItemArrayFromIDLists(
                         static_cast<UINT>(items.size()),
                         const_cast<PCIDLIST_ABSOLUTE_ARRAY>(items.data()),
                         &array);
  if (SUCCEEDED(hr)) {
    hr = array->BindToHandler(nullptr, BHID_DataObject, IID_PPV_ARGS(&data));
  }
  DWORD effect = DROPEFFECT_NONE;
  if (SUCCEEDED(hr)) {
    // The shell's own drag: Explorer's drag image and cursor feedback.
    hr = ::SHDoDragDrop(view_, data, nullptr, DROPEFFECT_COPY, &effect);
  }
  if (data) data->Release();
  if (array) array->Release();
  for (auto item : items) ::CoTaskMemFree(item);

  // The drag loop swallowed the button release, so Flutter still thinks the
  // mouse is pressed; end the press where the cursor is now.
  POINT cursor;
  ::GetCursorPos(&cursor);
  ::ScreenToClient(view_, &cursor);
  ::PostMessage(view_, WM_LBUTTONUP, 0, MAKELPARAM(cursor.x, cursor.y));

  if (FAILED(hr)) {
    result->Error("drag-failed", std::to_string(hr));
    return;
  }
  result->Success(EncodableValue(hr == DRAGDROP_S_DROP));
}
