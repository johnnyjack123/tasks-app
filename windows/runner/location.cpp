#include "location.h"

// windows.h first: shellapi.h depends on it.
#include <windows.h>

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <winrt/Windows.Devices.Geolocation.h>
#include <winrt/Windows.Foundation.h>

#include <chrono>
#include <string>
#include <utility>

// Built as a library of its own (CMakeLists.txt): C++/WinRT needs C++20
// coroutines and exceptions, which the rest of the runner leaves off.

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using winrt::Windows::Devices::Geolocation::GeolocationAccessStatus;
using winrt::Windows::Devices::Geolocation::Geolocator;
using winrt::Windows::Devices::Geolocation::PositionAccuracy;

using Result = std::unique_ptr<flutter::MethodResult<EncodableValue>>;

std::string AccessName(GeolocationAccessStatus status) {
  switch (status) {
    case GeolocationAccessStatus::Allowed:
      return "allowed";
    case GeolocationAccessStatus::Denied:
      return "denied";
    default:
      return "unspecified";
  }
}

// Each coroutine returns to the thread it started on before it answers
// (`co_await caller`): a WinRT operation completes on a thread pool thread,
// and Flutter takes answers only on its platform thread.

winrt::fire_and_forget Access(Result result) {
  winrt::apartment_context caller;
  std::string access = "unspecified";
  try {
    // For an app outside the Store this reads the privacy setting; recent
    // Windows 11 asks the user the first time instead.
    access = AccessName(co_await Geolocator::RequestAccessAsync());
  } catch (...) {
    // No location service at all, as on some trimmed Windows editions.
  }
  co_await caller;
  result->Success(EncodableValue(access));
}

winrt::fire_and_forget Position(Result result) {
  winrt::apartment_context caller;
  EncodableValue position;
  try {
    if (co_await Geolocator::RequestAccessAsync() ==
        GeolocationAccessStatus::Allowed) {
      Geolocator locator;
      locator.DesiredAccuracy(PositionAccuracy::Default);
      // A fix up to a minute old will do; a new one takes a Wi-Fi scan,
      // seconds as a rule, and is given up after half a minute.
      const auto fix = co_await locator.GetGeopositionAsync(
          std::chrono::minutes(1), std::chrono::seconds(30));
      const auto coordinate = fix.Coordinate();
      const auto point = coordinate.Point().Position();
      position = EncodableValue(EncodableMap{
          {EncodableValue("latitude"), EncodableValue(point.Latitude)},
          {EncodableValue("longitude"), EncodableValue(point.Longitude)},
          {EncodableValue("accuracy"), EncodableValue(coordinate.Accuracy())},
      });
    }
  } catch (...) {
    // Location off, no fix in time, or nothing to locate by: no position.
  }
  co_await caller;
  result->Success(position);
}

}  // namespace

Location::Location(flutter::BinaryMessenger* messenger)
    : channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "todo_app/location",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([](const auto& call, Result result) {
    const std::string& method = call.method_name();
    if (method == "position") {
      Position(std::move(result));
    } else if (method == "access") {
      Access(std::move(result));
    } else if (method == "openSettings") {
      ::ShellExecuteW(nullptr, L"open", L"ms-settings:privacy-location",
                      nullptr, nullptr, SW_SHOWNORMAL);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
}

Location::~Location() { channel_->SetMethodCallHandler(nullptr); }
