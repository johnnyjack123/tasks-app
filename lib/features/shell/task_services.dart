import 'package:flutter/widgets.dart';

import '../attachments/attachment_service.dart';
import '../reminders/place_finder.dart';
import '../reminders/reminder_scheduler.dart';
import '../reminders/saved_places.dart';

/// Services the task details use beyond the store, provided once for the
/// whole app instead of passed through every widget on the way.
class TaskServices extends InheritedWidget {
  const TaskServices({
    super.key,
    this.attachments,
    this.places,
    this.savedPlaces,
    this.reminders,
    required super.child,
  });

  /// Null where files cannot be kept (tests, the design gallery).
  final AttachmentService? attachments;

  /// Null where places cannot be picked (all but Android and Windows).
  final PlaceFinder? places;

  /// Null where nothing is stored (tests, the design gallery): tasks then
  /// show their places as they came.
  final SavedPlacesController? savedPlaces;

  /// Null where the platform cannot remind: the details then do not say
  /// when a deadline reminds.
  final ReminderSettingsController? reminders;

  static TaskServices? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TaskServices>();

  @override
  bool updateShouldNotify(TaskServices old) =>
      old.attachments != attachments ||
      old.places != places ||
      old.savedPlaces != savedPlaces ||
      old.reminders != reminders;
}
