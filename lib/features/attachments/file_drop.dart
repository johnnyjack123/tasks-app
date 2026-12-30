import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_drag.dart';
import 'attachment_service.dart';

/// Which task files dragged in from the file manager would land on.
///
/// Task rows and the details panel register as [FileDropTarget]s; the
/// pointer position from the platform is matched against their bounds.
class FileDropController extends ChangeNotifier {
  final _targets = <_Target>[];
  String? _hovered;

  /// The task under files being dragged over the window, if any.
  String? get hovered => _hovered;

  void _register(_Target target) => _targets.add(target);
  void _unregister(_Target target) => _targets.remove(target);

  String? taskAt(Offset position) => _targetAt(position)?.taskId;

  _Target? _targetAt(Offset position) {
    // Later registrations are drawn later, i.e. on top.
    for (final target in _targets.reversed) {
      final box = target.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final local = box.globalToLocal(position);
      if ((Offset.zero & box.size).contains(local)) return target;
    }
    return null;
  }

  void _hover(String? taskId) {
    if (taskId == _hovered) return;
    _hovered = taskId;
    notifyListeners();
  }
}

class _Target {
  _Target(this.taskId, this.context);
  final String taskId;
  final BuildContext context;
}

/// Receives files dragged onto the window and hands those dropped on a
/// task to [onDrop]. Where the platform has no file drag ([FileDrag]),
/// it only provides the controller.
class FileDropScope extends StatefulWidget {
  const FileDropScope({super.key, required this.onDrop, required this.child});

  /// Throws [AttachmentsNotAdded] for files it could not take; the scope
  /// says so where they were dropped.
  final Future<void> Function(String taskId, List<String> paths) onDrop;
  final Widget child;

  static FileDropController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_FileDropInherited>()
      ?.controller;

  @override
  State<FileDropScope> createState() => _FileDropScopeState();
}

class _FileDropScopeState extends State<FileDropScope> {
  final _controller = FileDropController();

  @override
  void initState() {
    super.initState();
    if (FileDrag.supported) FileDrag.addListener(_onEvent);
  }

  @override
  void dispose() {
    if (FileDrag.supported) FileDrag.removeListener(_onEvent);
    _controller.dispose();
    super.dispose();
  }

  void _onEvent(FileDragEvent event) {
    switch (event) {
      case FileDragMove(:final position):
        _controller._hover(_controller.taskAt(position));
      case FileDragLeave():
        _controller._hover(null);
      case FileDrop(:final position, :final paths):
        _controller._hover(null);
        final target = _controller._targetAt(position);
        if (target != null && paths.isNotEmpty) {
          unawaited(_drop(target, paths));
        }
    }
  }

  Future<void> _drop(_Target target, List<String> paths) async {
    try {
      await widget.onDrop(target.taskId, paths);
    } on AttachmentsNotAdded catch (error) {
      // The scope sits above the app; the row dropped on is inside it.
      final context = target.context;
      if (!context.mounted) return;
      AppToastHost.show(
        context,
        message: AppLocalizations.of(
          context,
        ).attachmentAddFailed(error.names.join(', ')),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      _FileDropInherited(controller: _controller, child: widget.child);
}

class _FileDropInherited extends InheritedWidget {
  const _FileDropInherited({required this.controller, required super.child});

  final FileDropController controller;

  @override
  bool updateShouldNotify(_FileDropInherited old) =>
      old.controller != controller;
}

/// A place files can be dropped on to attach them to [taskId]; outlined in
/// the accent colour while files hover over it.
class FileDropTarget extends StatefulWidget {
  const FileDropTarget({
    super.key,
    required this.taskId,
    required this.child,
    this.borderRadius,
  });

  final String taskId;
  final Widget child;
  final BorderRadius? borderRadius;

  @override
  State<FileDropTarget> createState() => _FileDropTargetState();
}

class _FileDropTargetState extends State<FileDropTarget> {
  FileDropController? _controller;
  late _Target _target = _Target(widget.taskId, context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = FileDropScope.maybeOf(context);
    if (controller == _controller) return;
    _controller?._unregister(_target);
    _controller = controller?.._register(_target);
  }

  @override
  void didUpdateWidget(FileDropTarget old) {
    super.didUpdateWidget(old);
    if (old.taskId == widget.taskId) return;
    _controller?._unregister(_target);
    _target = _Target(widget.taskId, context);
    _controller?._register(_target);
  }

  @override
  void dispose() {
    _controller?._unregister(_target);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    final tokens = context.tokens;
    return ListenableBuilder(
      listenable: controller,
      child: widget.child,
      builder: (context, child) {
        final hovered = controller.hovered == widget.taskId;
        return AnimatedContainer(
          duration: tokens.motion.quick,
          curve: tokens.motion.standardCurve,
          foregroundDecoration: BoxDecoration(
            borderRadius:
                widget.borderRadius ?? BorderRadius.circular(tokens.radii.md),
            border: Border.all(
              color: hovered
                  ? tokens.colors.accent.control
                  : tokens.colors.accent.control.withValues(alpha: 0),
              width: 2,
            ),
          ),
          child: child,
        );
      },
    );
  }
}
