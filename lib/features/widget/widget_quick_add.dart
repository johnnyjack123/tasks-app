import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../settings/language_controller.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import '../tasks/ui/quick_add_sheet.dart';

/// Where the "+" of a home-screen widget showing [source] adds a task, as
/// the app's "+" does in that list or smart list; null without lists.
QuickAddTarget? widgetQuickAddTarget(TaskStore store, String source) {
  final lists = store.lists;
  if (source.startsWith('list:')) {
    final listId = source.substring('list:'.length);
    if (store.listById(listId) != null) {
      return (listId: listId, dueDate: null, flagged: false);
    }
  }
  if (lists.isEmpty) return null;
  final kind = SmartList.values.asNameMap()[source.replaceFirst('smart:', '')];
  return (
    listId: lists.first.id,
    // Due today in the views that only show tasks with a date.
    dueDate: kind == SmartList.today || kind == SmartList.scheduled
        ? store.today
        : null,
    flagged: kind == SmartList.flagged,
  );
}

/// The quick add sheet alone, over the home screen: what the "+" of the
/// home-screen widget opens (QuickAddActivity.kt, whose window is
/// transparent). Hands the task to [onDone], or null when dismissed.
class WidgetQuickAddApp extends StatefulWidget {
  const WidgetQuickAddApp({
    super.key,
    required this.store,
    required this.target,
    required this.theme,
    required this.language,
    required this.onDone,
  });

  /// The tasks as they were read, to show the list's name and colour.
  final TaskStore store;
  final QuickAddTarget target;
  final ThemeController theme;
  final LanguageController language;
  final ValueChanged<QuickAddDraft?> onDone;

  @override
  State<WidgetQuickAddApp> createState() => _WidgetQuickAddAppState();
}

class _WidgetQuickAddAppState extends State<WidgetQuickAddApp> {
  bool _asked = false;

  // The title field asks for the keyboard as the sheet opens, often before
  // Android gave the new window focus, and Android drops a request made
  // then: the cursor blinks, but no keyboard. Flutter reports the focus as
  // "resumed", so the request is made again then.
  late final _focus = AppLifecycleListener(
    onResume: () =>
        SystemChannels.textInput.invokeMethod<void>('TextInput.show'),
  );

  @override
  void initState() {
    super.initState();
    _focus;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _ask(BuildContext context) async {
    final draft = await showQuickAddDraft(
      context,
      store: widget.store,
      target: widget.target,
    );
    widget.onDone(draft);
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      debugShowCheckedModeBanner: false,
      locale: widget.language.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => AppThemeHost(
        controller: widget.theme,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Color(0x00000000),
            systemNavigationBarColor: Color(0x00000000),
            systemNavigationBarContrastEnforced: false,
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      // Nothing of its own: the home screen shows through, under the
      // sheet's dimmed backdrop.
      home: Builder(
        builder: (context) {
          if (!_asked) {
            _asked = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _ask(context));
          }
          return const SizedBox.expand();
        },
      ),
    );
  }
}
