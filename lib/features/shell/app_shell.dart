import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../design/design.dart';
import '../../design/gallery/design_gallery.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/window_chrome.dart';
import '../settings/language_controller.dart';
import '../settings/settings_page.dart';
import '../google/google_client_controller.dart';
import '../reminders/reminder_scheduler.dart';
import '../reminders/reminder_settings_section.dart';
import '../sync/nextcloud_account.dart';
import '../sync/sync_controller.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import '../tasks/ui/list_editor.dart';
import '../tasks/ui/task_actions.dart';
import '../tasks/ui/task_inspector.dart';
import '../tasks/ui/task_pane.dart';
import '../tasks/ui/task_view_controller.dart';
import 'destination.dart';
import 'sidebar.dart';
import 'task_links.dart';

/// Top-level layout: sidebar, content and details panel side by side, or
/// one at a time on narrow windows.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.store,
    required this.themeController,
    required this.languageController,
    this.accountController,
    this.googleClient,
    this.syncController,
    this.reminderSettings,
    this.notificationPermission,
    this.taskLinks,
    this.view,
    this.systemBackdropAvailable = false,
  });

  final TaskStore store;
  final ThemeController themeController;
  final LanguageController languageController;

  /// Null where the account cannot be stored safely; see [showSettings].
  final AccountController? accountController;

  /// Remembers the Google OAuth client for imports; in memory when null.
  final GoogleClientController? googleClient;
  final SyncController? syncController;

  /// Null where reminders are not supported, which hides their settings.
  final ReminderSettingsController? reminderSettings;

  /// Null where the system needs no consent to notify.
  final NotificationPermission? notificationPermission;

  /// Tasks to show on request from outside, e.g. a clicked reminder.
  final TaskLinks? taskLinks;

  /// Selection and folded subtasks, kept by the caller to remember the
  /// latter; the shell's own when null.
  final TaskViewController? view;
  final bool systemBackdropAvailable;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final GoogleClientController _googleClient =
      widget.googleClient ?? GoogleClientController();

  Destination _destination = const SmartDestination(SmartList.today);
  bool _narrowShowsContent = false;

  late final TaskViewController _view = widget.view ?? TaskViewController();
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'search');
  final FocusNode _newTaskFocus = FocusNode(debugLabel: 'new task');

  @override
  void initState() {
    super.initState();
    widget.taskLinks?.addListener(_openLinkedTask);
    // A reminder may have started the app before this state existed.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openLinkedTask());
  }

  /// Shows the task in its list with its details open.
  void _openLinkedTask() {
    final taskId = widget.taskLinks?.take();
    if (taskId == null || !mounted) return;
    final task = _store.visibleTaskById(taskId);
    if (task == null) return;
    _select(ListDestination(task.listId));
    _view.openDetails(taskId);
  }

  @override
  void dispose() {
    widget.taskLinks?.removeListener(_openLinkedTask);
    if (widget.view == null) _view.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _newTaskFocus.dispose();
    super.dispose();
  }

  TaskStore get _store => widget.store;
  TaskActions get _actions => TaskActions(context, _store, _view);
  bool get _searching => _search.text.trim().isNotEmpty;

  void _select(Destination destination) {
    _search.clear();
    _view.clear();
    setState(() {
      _destination = destination;
      _narrowShowsContent = true;
    });
  }

  void _addList() {
    final l10n = AppLocalizations.of(context);
    final list = _store.addList(name: l10n.newListName);
    _select(ListDestination(list.id));
  }

  void _editList(String listId) {
    unawaited(
      showListEditor(
        context,
        store: _store,
        listId: listId,
        onDelete: () => _deleteList(listId),
      ),
    );
  }

  void _deleteList(String listId) {
    final l10n = AppLocalizations.of(context);
    final deleted = _store.deleteList(listId);
    if (deleted == null) return;
    if (_destination == ListDestination(listId)) {
      _select(const SmartDestination(SmartList.today));
    }
    AppToastHost.show(
      context,
      message: l10n.listDeleted(deleted.list.name),
      actionLabel: l10n.undo,
      onAction: () => _store.restoreList(deleted),
    );
  }

  void _taskDroppedOnSmartList(String taskId, SmartList kind) {
    switch (kind) {
      case SmartList.today:
        _actions.setDueToday(taskId);
      case SmartList.flagged:
        _store.updateTask(taskId, flagged: true);
      case SmartList.scheduled || SmartList.all:
        break;
    }
  }

  void _clearSearch() {
    if (!_searching && !_searchFocus.hasFocus) return;
    _search.clear();
    _searchFocus.unfocus();
    setState(() {});
  }

  void _openSettings() {
    unawaited(
      showSettings(
        context,
        store: widget.store,
        googleClient: _googleClient,
        controller: widget.themeController,
        language: widget.languageController,
        account: widget.accountController,
        sync: widget.syncController,
        reminders: widget.reminderSettings,
        notificationPermission: widget.notificationPermission,
        systemBackdropAvailable: widget.systemBackdropAvailable,
      ),
    );
  }

  void _openDesignGallery() {
    unawaited(
      Navigator.of(
        context,
      ).push(CupertinoPageRoute<void>(builder: (_) => const DesignGallery())),
    );
  }

  Map<ShortcutActivator, VoidCallback> get _shortcuts => {
    const SingleActivator(LogicalKeyboardKey.keyN, control: true):
        _newTaskFocus.requestFocus,
    const SingleActivator(LogicalKeyboardKey.keyN, meta: true):
        _newTaskFocus.requestFocus,
    const SingleActivator(LogicalKeyboardKey.keyF, control: true):
        _searchFocus.requestFocus,
    const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
        _searchFocus.requestFocus,
    const SingleActivator(LogicalKeyboardKey.comma, control: true):
        _openSettings,
    const SingleActivator(LogicalKeyboardKey.comma, meta: true): _openSettings,
    const SingleActivator(LogicalKeyboardKey.escape): _clearSearch,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final metrics = tokens.metrics;

    return CallbackShortcuts(
      bindings: _shortcuts,
      child: FocusScope(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow =
                constraints.maxWidth < metrics.narrowLayoutBreakpoint;
            final sidebar = Sidebar(
              sync: widget.syncController,
              store: _store,
              selected: _searching ? null : _destination,
              onSelect: _select,
              searchController: _search,
              searchFocusNode: _searchFocus,
              onSearchChanged: (_) => setState(() {
                if (_searching) _narrowShowsContent = true;
              }),
              onAddList: _addList,
              onEditList: _editList,
              onDeleteList: _deleteList,
              onTaskDroppedOnList: _actions.moveToList,
              onTaskDroppedOnSmartList: _taskDroppedOnSmartList,
              onOpenSettings: _openSettings,
              onOpenDesignGallery: _openDesignGallery,
            );
            final showsWaiting =
                !_searching &&
                _destination == const SmartDestination(SmartList.scheduled);
            final content = TaskPane(
              store: _store,
              view: _view,
              destination: _destination,
              searchQuery: _search.text,
              newTaskFocusNode: _newTaskFocus,
              onOpenListInfo: _editList,
              onBack: narrow
                  ? () => setState(() => _narrowShowsContent = false)
                  : null,
            );

            if (narrow) {
              // Android's back button closes the details, then returns to
              // the sidebar, and only then leaves the app.
              return PopScope(
                canPop: !_narrowShowsContent,
                onPopInvokedWithResult: (didPop, _) {
                  if (didPop) return;
                  if (_view.detailsId != null) {
                    _view.closeDetails();
                  } else {
                    setState(() => _narrowShowsContent = false);
                  }
                },
                child: AppPageTurn(
                  showFront: _narrowShowsContent,
                  onShowFrontChanged: (front) =>
                      setState(() => _narrowShowsContent = front),
                  back: sidebar,
                  // Phones open details as a page of their own; a narrow
                  // desktop window keeps the floating panel.
                  front: tokens.isTouchPlatform
                      ? _DetailsPage(
                          store: _store,
                          view: _view,
                          showsWaiting: showsWaiting,
                          child: content,
                        )
                      : _DetailsLayout(
                          store: _store,
                          view: _view,
                          docked: false,
                          showsWaiting: showsWaiting,
                          child: content,
                        ),
                ),
              );
            }
            final contentWidth =
                constraints.maxWidth - metrics.sidebarWidth - metrics.hairline;
            return Row(
              children: [
                SizedBox(width: metrics.sidebarWidth, child: sidebar),
                const AppVerticalDivider(),
                Expanded(
                  child: _DetailsLayout(
                    store: _store,
                    view: _view,
                    showsWaiting: showsWaiting,
                    docked:
                        contentWidth - metrics.inspectorWidth >=
                        metrics.inspectorDockMinContent,
                    child: content,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Whether the details of [taskId] have a task to show. A repeating task
/// ticked off goes out of sight until its next date, and its details close
/// with it, except where it stays in view: in Scheduled ([showsWaiting]),
/// which lists it at that date.
bool _hasDetails(TaskStore store, String taskId, {required bool showsWaiting}) {
  final task = store.taskById(taskId);
  return task != null && (showsWaiting || !store.isWaiting(task));
}

/// A phone's details: a page that turns over the list, brought in by a row
/// swiped toward the start (see [AppPageTurn.maybeOf]) or a tap, and sent
/// back with a swipe toward the end, the back button or Android's back.
class _DetailsPage extends StatefulWidget {
  const _DetailsPage({
    required this.store,
    required this.view,
    required this.showsWaiting,
    required this.child,
  });

  final TaskStore store;
  final TaskViewController view;

  /// See [_hasDetails].
  final bool showsWaiting;
  final Widget child;

  @override
  State<_DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends State<_DetailsPage> {
  /// Keeps the page's content while it turns away.
  String? _shownId;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final view = widget.view;
    return ListenableBuilder(
      listenable: Listenable.merge([view, store]),
      builder: (context, _) {
        final id = view.detailsId;
        final open =
            id != null &&
            _hasDetails(store, id, showsWaiting: widget.showsWaiting);
        if (open) _shownId = id;
        final shownId = _shownId;
        return AppPageTurn(
          showFront: open,
          canTurnForward: false,
          onShowFrontChanged: (front) {
            if (!front) view.closeDetails();
          },
          // Turned away for good: the details out of view would otherwise
          // be built again with every change to the store, each keystroke
          // in the list included.
          onSettled: (front) {
            if (front || _shownId == null) return;
            // After the frame: a turn may settle while the tree builds.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && view.detailsId == null) {
                setState(() => _shownId = null);
              }
            });
          },
          back: widget.child,
          front: shownId == null
              ? const SizedBox.shrink()
              : TaskInspector(
                  store: store,
                  view: view,
                  taskId: shownId,
                  asPage: true,
                ),
        );
      },
    );
  }
}

/// Shows the details panel next to the content when there is room, or
/// floating over it when there is not, sliding it in and out.
class _DetailsLayout extends StatefulWidget {
  const _DetailsLayout({
    required this.store,
    required this.view,
    required this.docked,
    required this.showsWaiting,
    required this.child,
  });

  final TaskStore store;
  final TaskViewController view;
  final bool docked;

  /// See [_hasDetails].
  final bool showsWaiting;
  final Widget child;

  @override
  State<_DetailsLayout> createState() => _DetailsLayoutState();
}

class _DetailsLayoutState extends State<_DetailsLayout> {
  /// Keeps the panel's content while it animates out.
  String? _shownId;

  /// Counts openings, so a panel swiped away starts in place next time.
  int _openings = 0;
  bool _wasOpen = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;
    final width = tokens.metrics.inspectorWidth;
    final margin = tokens.spacing.sm;
    final captionHeight = captionInset(context).height;
    final media = MediaQuery.of(context);
    final store = widget.store;
    final view = widget.view;

    return ListenableBuilder(
      listenable: Listenable.merge([view, store]),
      builder: (context, _) {
        final id = view.detailsId;
        final open =
            id != null &&
            _hasDetails(store, id, showsWaiting: widget.showsWaiting);
        if (open) _shownId = id;
        if (open && !_wasOpen) _openings++;
        _wasOpen = open;
        final shownId = _shownId;
        final panel = shownId == null
            ? null
            : CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape):
                      view.closeDetails,
                },
                child: FocusTraversalGroup(
                  child: TaskInspector(
                    store: store,
                    view: view,
                    taskId: shownId,
                  ),
                ),
              );

        return TweenAnimationBuilder<double>(
          tween: Tween(end: open ? 1 : 0),
          duration: open ? motion.standard : motion.exit,
          curve: open ? motion.enterCurve : motion.exitCurve,
          onEnd: () {
            if (!open && _shownId != null) setState(() => _shownId = null);
          },
          child: panel,
          builder: (context, t, panel) {
            final visible = panel != null && t > 0;
            if (widget.docked) {
              return Row(
                children: [
                  Expanded(
                    child: CaptionClearance(
                      fraction: visible ? 1 - t : 1,
                      child: widget.child,
                    ),
                  ),
                  if (visible)
                    SizedBox(
                      width: width * t,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: AlignmentDirectional.centerStart,
                          minWidth: width,
                          maxWidth: width,
                          child: Row(
                            children: [
                              const AppVerticalDivider(),
                              Expanded(
                                child: ColoredBox(
                                  color: tokens.colors.sidebar,
                                  child: panel,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            }
            return LayoutBuilder(
              builder: (context, constraints) {
                final panelWidth = math.min(
                  width,
                  constraints.maxWidth - 2 * margin,
                );
                return Stack(
                  children: [
                    Positioned.fill(child: widget.child),
                    if (visible)
                      PositionedDirectional(
                        top: captionHeight + margin + media.padding.top,
                        bottom:
                            margin +
                            math.max(
                              media.viewInsets.bottom,
                              media.padding.bottom,
                            ),
                        end: margin,
                        width: panelWidth,
                        child: Opacity(
                          opacity: t,
                          child: Transform.translate(
                            offset: Offset((1 - t) * (panelWidth + margin), 0),
                            child: AppSwipeDismiss(
                              key: ValueKey(_openings),
                              onDismissed: view.closeDetails,
                              child: AppSurface(
                                level: AppSurfaceLevel.overlay,
                                // Floats below the caption buttons already.
                                child: CaptionClearance(
                                  fraction: 0,
                                  child: panel,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
