import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/window_chrome.dart';
import '../sync/sync_button.dart';
import '../sync/sync_controller.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import '../tasks/ui/task_drag.dart';
import '../tasks/ui/task_presentation.dart';
import 'destination.dart';

/// Navigation column: search, smart-list tiles and the user's lists.
///
/// Lists can be reordered by dragging; tasks dragged from the content area
/// can be dropped on a list (move) or on the Today and Flagged tiles.
class Sidebar extends StatefulWidget {
  const Sidebar({
    super.key,
    required this.store,
    required this.selected,
    required this.onSelect,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchChanged,
    required this.onAddList,
    required this.onEditList,
    required this.onDeleteList,
    required this.onTaskDroppedOnList,
    required this.onTaskDroppedOnSmartList,
    required this.onOpenSettings,
    this.onOpenDesignGallery,
    this.sync,
  });

  final TaskStore store;

  /// Null while a search is active, so no item appears selected.
  final Destination? selected;
  final ValueChanged<Destination> onSelect;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddList;
  final ValueChanged<String> onEditList;
  final ValueChanged<String> onDeleteList;
  final void Function(String taskId, String listId) onTaskDroppedOnList;
  final void Function(String taskId, SmartList kind) onTaskDroppedOnSmartList;
  final VoidCallback onOpenSettings;
  final VoidCallback? onOpenDesignGallery;

  /// Shows the sync button when given.
  final SyncController? sync;

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final ScrollController _scroll = ScrollController();
  String? _draggingListId;

  /// The list a dragged list would land next to, and on which side.
  ({String listId, TaskDropZone zone})? _listHover;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    final horizontal = EdgeInsets.symmetric(horizontal: spacing.md);
    final openGallery = widget.onOpenDesignGallery;
    final store = widget.store;

    final captionHeight = captionInset(context).height;

    return ColoredBox(
      color: tokens.hasSystemBackdrop
          ? tokens.colors.sidebarOverBackdrop
          : tokens.colors.sidebar,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // With a custom title bar, the strip above the search field is
            // where the window is grabbed, like the title bar it replaces.
            // On phones the status bar takes the top instead.
            SizedBox(
              height:
                  (captionHeight > 0 ? captionHeight : spacing.md) +
                  MediaQuery.paddingOf(context).top,
              child: const WindowDragArea(),
            ),
            Padding(
              padding: horizontal,
              child: AppSearchField(
                controller: widget.searchController,
                focusNode: widget.searchFocusNode,
                placeholder: l10n.searchPlaceholder,
                onChanged: widget.onSearchChanged,
              ),
            ),
            SizedBox(height: spacing.md),
            Padding(
              padding: horizontal,
              child: _SmartTileGrid(
                store: store,
                selected: widget.selected,
                onSelect: widget.onSelect,
                onTaskDropped: widget.onTaskDroppedOnSmartList,
              ),
            ),
            Padding(
              padding: horizontal,
              child: AppSectionHeader(label: l10n.myLists),
            ),
            Expanded(
              child: AppDragAutoScroll(
                controller: _scroll,
                active: _draggingListId != null,
                child: ListView(
                  controller: _scroll,
                  padding: horizontal,
                  children: [
                    for (final list in store.lists) _listItem(context, list),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                spacing.sm,
                spacing.xs,
                spacing.sm,
                spacing.sm + MediaQuery.paddingOf(context).bottom,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppLabelButton(
                        icon: AppIcons.add,
                        label: l10n.addList,
                        onPressed: widget.onAddList,
                      ),
                    ),
                  ),
                  if (widget.sync case final sync?) SyncButton(sync: sync),
                  AppIconButton(
                    icon: AppIcons.settings,
                    semanticLabel: l10n.settings,
                    onPressed: widget.onOpenSettings,
                  ),
                  if (kDebugMode && openGallery != null)
                    AppIconButton(
                      icon: AppIcons.designGallery,
                      semanticLabel: l10n.designGallery,
                      onPressed: openGallery,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listItem(BuildContext context, TaskList list) {
    final tokens = context.tokens;
    final l10n = AppLocalizations.of(context);
    final store = widget.store;
    final accent = tokens.colors.hue(hueOf(list.color));
    final destination = ListDestination(list.id);
    final badge = AppIconBadge(icon: iconOf(list.icon), accent: accent);

    bool accepts(Object? data) => switch (data) {
      TaskDragData(:final taskId) => store.taskById(taskId)?.listId != list.id,
      ListDragData(:final listId) => listId != list.id,
      _ => false,
    };

    return Builder(
      key: ValueKey(list.id),
      builder: (targetContext) => DragTarget<Object>(
        onWillAcceptWithDetails: (details) => accepts(details.data),
        onMove: (details) {
          final data = details.data;
          if (data is! ListDragData || !accepts(data)) return;
          final fraction = pointerFraction(
            targetContext,
            details.offset,
            data.grabOffset,
          );
          if (fraction == null) return;
          final hover = (
            listId: list.id,
            zone: dropZoneAt(fraction, allowInside: false),
          );
          if (hover != _listHover) setState(() => _listHover = hover);
        },
        onLeave: (_) {
          if (_listHover?.listId == list.id) setState(() => _listHover = null);
        },
        onAcceptWithDetails: (details) {
          switch (details.data) {
            case TaskDragData(:final taskId):
              widget.onTaskDroppedOnList(taskId, list.id);
            case ListDragData(:final listId):
              final zone = _listHover?.zone ?? TaskDropZone.after;
              store.moveList(
                listId,
                beforeId: zone == TaskDropZone.before ? list.id : null,
                afterId: zone == TaskDropZone.after ? list.id : null,
              );
          }
          setState(() => _listHover = null);
        },
        builder: (context, candidates, _) {
          final taskHovering = candidates.any((c) => c is TaskDragData);
          final hover = _listHover;
          final zone = hover?.listId == list.id ? hover!.zone : null;
          final dot = tokens.metrics.dropIndicatorDot;

          final item = AppContextMenuRegion(
            entries: () => [
              AppMenuItem(
                label: l10n.listInfo,
                icon: AppIcons.info,
                onSelected: () => widget.onEditList(list.id),
              ),
              const AppMenuSeparator(),
              AppMenuItem(
                label: l10n.deleteList,
                icon: AppIcons.delete,
                destructive: true,
                onSelected: () => widget.onDeleteList(list.id),
              ),
            ],
            // The list's draggable owns the long press; see onHeld below.
            longPress: false,
            child: AppSidebarItem(
              leading: badge,
              label: list.name,
              trailing: '${store.openCount(list.id)}',
              selected: widget.selected == destination,
              dropHighlighted: taskHovering,
              onPressed: () => widget.onSelect(destination),
            ),
          );

          return Stack(
            clipBehavior: Clip.none,
            children: [
              _draggableList(
                list,
                badge,
                item,
                onHeld: (position) => item.open(context, position),
              ),
              if (zone != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: zone == TaskDropZone.before ? -dot / 2 : null,
                  bottom: zone == TaskDropZone.after ? -dot / 2 : null,
                  child: const AppDropIndicator(),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _draggableList(
    TaskList list,
    Widget badge,
    Widget child, {
    ValueChanged<Offset>? onHeld,
  }) {
    final tokens = context.tokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final data = ListDragData(list.id);
        final feedback = AppDragFeedback(
          width: constraints.maxWidth,
          child: Row(
            children: [
              badge,
              SizedBox(width: tokens.spacing.sm),
              Expanded(
                child: Text(
                  list.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.body.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        );
        final source = Opacity(
          opacity: _draggingListId == list.id
              ? tokens.colors.dragSourceOpacity
              : 1,
          child: child,
        );
        void started() => setState(() => _draggingListId = list.id);
        void ended() => setState(() {
          _draggingListId = null;
          _listHover = null;
        });
        return AppDraggable<ListDragData>(
          data: data,
          feedback: feedback,
          dragAnchorStrategy: data.anchor,
          onDragStarted: started,
          onDragEnd: (_) => ended(),
          onHeld: onHeld,
          child: source,
        );
      },
    );
  }
}

class _SmartTileGrid extends StatelessWidget {
  const _SmartTileGrid({
    required this.store,
    required this.selected,
    required this.onSelect,
    required this.onTaskDropped,
  });

  final TaskStore store;
  final Destination? selected;
  final ValueChanged<Destination> onSelect;
  final void Function(String taskId, SmartList kind) onTaskDropped;

  /// Smart lists that mean something as a drop target: Today sets the due
  /// date, Flagged sets the flag.
  static const _dropTargets = {SmartList.today, SmartList.flagged};

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final gap = tokens.spacing.sm;
    final l10n = AppLocalizations.of(context);

    Widget tile(SmartList kind) {
      final style = SmartListStyle.of(kind, l10n);
      final destination = SmartDestination(kind);
      Widget build(bool dropHighlighted) => AppSmartTile(
        icon: style.icon,
        label: style.label,
        count: store.smartCount(kind),
        accent: tokens.colors.hue(style.hue),
        selected: selected == destination,
        dropHighlighted: dropHighlighted,
        onPressed: () => onSelect(destination),
      );
      return Expanded(
        child: _dropTargets.contains(kind)
            ? DragTarget<TaskDragData>(
                onAcceptWithDetails: (details) =>
                    onTaskDropped(details.data.taskId, kind),
                builder: (context, candidates, _) =>
                    build(candidates.isNotEmpty),
              )
            : build(false),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            tile(SmartList.today),
            SizedBox(width: gap),
            tile(SmartList.scheduled),
          ],
        ),
        SizedBox(height: gap),
        Row(
          children: [
            tile(SmartList.all),
            SizedBox(width: gap),
            tile(SmartList.flagged),
          ],
        ),
      ],
    );
  }
}
