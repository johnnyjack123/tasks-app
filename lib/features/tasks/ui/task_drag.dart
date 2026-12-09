import 'package:flutter/widgets.dart';

/// Payload of a dragged task.
class TaskDragData {
  TaskDragData(this.taskId, {required this.grabOffset});

  final String taskId;

  /// Pointer position relative to the top-left corner of the drag feedback.
  /// Drop targets add it to the feedback position to get the pointer.
  final Offset grabOffset;

  /// Places the feedback at [grabOffset] from the pointer.
  Offset anchor(
    Draggable<Object> draggable,
    BuildContext context,
    Offset position,
  ) => grabOffset;
}

/// Payload of a dragged list in the sidebar.
class ListDragData {
  ListDragData(this.listId);

  final String listId;
  Offset grabOffset = Offset.zero;

  Offset anchor(
    Draggable<Object> draggable,
    BuildContext context,
    Offset position,
  ) {
    return grabOffset = childDragAnchorStrategy(draggable, context, position);
  }
}

/// Where a dragged item lands relative to the row under the pointer.
enum TaskDropZone { before, inside, after }

/// Maps the pointer's vertical position within a row (0 = top, 1 = bottom)
/// to a drop zone; without nesting the row is split in half.
///
/// With nesting the middle half of a row nests the item and the outer
/// quarters insert it next to the row. The space between two rows is made
/// of the bottom quarter of one and the top quarter of the next, so
/// "between" and "inside" get the same height.
TaskDropZone dropZoneAt(double fraction, {required bool allowInside}) {
  if (!allowInside) {
    return fraction < 0.5 ? TaskDropZone.before : TaskDropZone.after;
  }
  if (fraction < 0.25) return TaskDropZone.before;
  if (fraction > 0.75) return TaskDropZone.after;
  return TaskDropZone.inside;
}

/// Vertical pointer position within the render box of [context], as a
/// fraction of its height; null before layout.
double? pointerFraction(
  BuildContext context,
  Offset feedbackOffset,
  Offset grabOffset,
) {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize || box.size.height == 0) return null;
  final local = box.globalToLocal(feedbackOffset + grabOffset);
  return local.dy / box.size.height;
}
