#ifndef RUNNER_LOCATION_H_
#define RUNNER_LOCATION_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <atomic>
#include <memory>

// Where the PC is, for location reminders, over the channel
// "todo_app/location" (lib/features/reminders/windows_places.dart):
//  - access: "allowed", "denied" or "unspecified", whether Windows lets
//    desktop apps read the location (Settings > Privacy > Location);
//  - openSettings: opens that page of the Settings app;
//  - position: {latitude, longitude, accuracy (metres)}, or null without
//    access or a fix.
//
// Through Windows.Devices.Geolocation, which locates a PC without GPS by
// the Wi-Fi networks around it. The thread that creates this must be a
// single-threaded COM apartment with a running message loop: the answers
// come back on it, as Flutter requires.
class Location {
 public:
  explicit Location(flutter::BinaryMessenger* messenger);
  ~Location();

  Location(const Location&) = delete;
  Location& operator=(const Location&) = delete;

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  // False once this is gone, with the engine: a fix that comes later (up
  // to 30 s, as when the window closes meanwhile) is then not answered.
  std::shared_ptr<std::atomic<bool>> alive_ =
      std::make_shared<std::atomic<bool>>(true);
};

#endif  // RUNNER_LOCATION_H_
