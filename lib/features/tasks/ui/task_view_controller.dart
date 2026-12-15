import 'package:flutter/foundation.dart';

/// UI state shared by the task list and the details panel: the selected
/// task, whether its details are open, which subtask trees are collapsed and
/// whether completed tasks are shown.
class TaskViewController extends ChangeNotifier {
  String? _selectedId;
  bool _detailsOpen = false;
  bool _completedExpanded = false;
  final Set<String> _collapsed = {};

  /// Whether the completed section at the end of each list is unfolded;
  /// one setting for all lists, so it does not flip while browsing.
  bool get completedExpanded => _completedExpanded;

  void setCompletedExpanded(bool expanded) {
    if (expanded == _completedExpanded) return;
    _completedExpanded = expanded;
    notifyListeners();
  }

  String? get selectedId => _selectedId;

  /// The task shown in the details panel, if it is open.
  String? get detailsId => _detailsOpen ? _selectedId : null;

  bool isCollapsed(String taskId) => _collapsed.contains(taskId);

  /// Tasks whose subtasks are folded away. Remembered between runs
  /// (`AppSettingsStore.bindCollapsed`).
  Set<String> get collapsed => Set.unmodifiable(_collapsed);

  set collapsed(Set<String> taskIds) {
    if (setEquals(taskIds, _collapsed)) return;
    _collapsed
      ..clear()
      ..addAll(taskIds);
    notifyListeners();
  }

  /// Selects [taskId]; an open details panel follows the selection, like a
  /// macOS inspector.
  void select(String? taskId) {
    if (taskId == _selectedId) return;
    _selectedId = taskId;
    if (taskId == null) _detailsOpen = false;
    notifyListeners();
  }

  void openDetails(String taskId) {
    if (_selectedId == taskId && _detailsOpen) return;
    _selectedId = taskId;
    _detailsOpen = true;
    notifyListeners();
  }

  void closeDetails() {
    if (!_detailsOpen) return;
    _detailsOpen = false;
    notifyListeners();
  }

  void toggleDetails(String taskId) =>
      detailsId == taskId ? closeDetails() : openDetails(taskId);

  void setCollapsed(String taskId, bool collapsed) {
    final changed = collapsed
        ? _collapsed.add(taskId)
        : _collapsed.remove(taskId);
    if (changed) notifyListeners();
  }

  /// Drops selection and details, e.g. when navigating to another list.
  void clear() {
    if (_selectedId == null && !_detailsOpen) return;
    _selectedId = null;
    _detailsOpen = false;
    notifyListeners();
  }
}
