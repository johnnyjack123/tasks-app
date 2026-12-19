import 'package:flutter/widgets.dart';

import '../attachments/attachment_service.dart';
import '../reminders/geofences.dart';
import '../reminders/saved_places.dart';

/// Services the task details use beyond the store, provided once for the
/// whole app instead of passed through every widget on the way.
class TaskServices extends InheritedWidget {
  const TaskServices({
    super.key,
    this.attachments,
    this.places,
    this.savedPlaces,
    required super.child,
  });

  /// Null where files cannot be kept (tests, the design gallery).
  final AttachmentService? attachments;

  /// Null where the platform cannot watch places (all but Android).
  final GeofenceScheduler? places;

  /// Null where nothing is stored (tests, the design gallery): tasks then
  /// show their places as they came.
  final SavedPlacesController? savedPlaces;

  static TaskServices? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TaskServices>();

  @override
  bool updateShouldNotify(TaskServices old) =>
      old.attachments != attachments ||
      old.places != places ||
      old.savedPlaces != savedPlaces;
}
