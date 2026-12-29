import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../shell/shell_page.dart';
import '../tasks/domain/models.dart';
import '../tasks/ui/task_presentation.dart';
import 'auto_backup.dart';
import 'backup.dart';
import 'backup_folder.dart';
import 'restore_plan.dart';

/// The automatic backups of this device: whether and how often they are
/// written, where to, and the ones there are, each to restore.
Future<void> showBackups(BuildContext context, {required AutoBackup backups}) =>
    pushAppPage<void>(context, (_) => _BackupsPage(backups: backups));

/// The value the settings show for [settings].
String autoBackupValue(AppLocalizations l10n, AutoBackupSettings settings) =>
    settings.enabled ? _everyLabel(l10n, settings.every) : l10n.autoBackupOff;

String _everyLabel(AppLocalizations l10n, BackupEvery every) => switch (every) {
  BackupEvery.hourly => l10n.autoBackupHourly,
  BackupEvery.daily => l10n.autoBackupDaily,
  BackupEvery.weekly => l10n.autoBackupWeekly,
};

/// "Today, 14:30", "Mon, 21 Dec, 14:30".
String _timeLabel(AppLocalizations l10n, DateTime time, DateTime today) =>
    shortDueText(
      l10n,
      dateOnly(time),
      today,
      time: DayTime(time.hour, time.minute),
    );

/// Backups listed one by one; a year of hourly ones would be thousands.
const _shownBackups = 100;

class _BackupsPage extends StatefulWidget {
  const _BackupsPage({required this.backups});

  final AutoBackup backups;

  @override
  State<_BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends State<_BackupsPage> {
  bool _busy = false;

  AutoBackup get _backups => widget.backups;

  @override
  void initState() {
    super.initState();
    unawaited(_backups.refresh());
  }

  Future<void> _busyWith(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _update(AutoBackupSettings settings) => _backups.settings = settings;

  Future<void> _chooseFolder() async {
    final path = await getDirectoryPath(
      initialDirectory: _backups.folder.location,
    );
    if (path == null) return;
    _update(_backups.settings.copyWith(folder: path));
    await _backups.refresh();
  }

  Future<void> _backUpNow(AppLocalizations l10n) => _busyWith(() async {
    try {
      await _backups.backUpNow();
      if (mounted) AppToastHost.show(context, message: l10n.backupSaved);
    } on BackupFolderException {
      if (mounted) {
        AppToastHost.show(context, message: l10n.autoBackupUnreachable);
      }
    }
  });

  Future<void> _open(AppLocalizations l10n, BackupEntry entry) =>
      _busyWith(() async {
        final BackupContents contents;
        try {
          contents = await _backups.read(entry);
        } on BackupTooNewException {
          return _tell(l10n.backupTooNew);
        } on FormatException {
          return _tell(l10n.backupNotReadable);
        } on BackupFolderException {
          return _tell(l10n.autoBackupUnreachable);
        }
        if (mounted) await _preview(contents, entry.time);
      });

  Future<void> _openFile(AppLocalizations l10n) => _busyWith(() async {
    final text = await FileDialogs.openText(jsonFiles);
    if (text == null) return;
    final BackupContents contents;
    try {
      contents = parseBackup(text);
    } on BackupTooNewException {
      return _tell(l10n.backupTooNew);
    } on FormatException {
      return _tell(l10n.backupNotReadable);
    }
    if (mounted) await _preview(contents, contents.exportedAt);
  });

  Future<void> _preview(BackupContents contents, DateTime? time) =>
      pushAppPage<void>(
        context,
        (_) => _RestorePage(backups: _backups, contents: contents, time: time),
      );

  void _tell(String message) {
    if (mounted) AppToastHost.show(context, message: message);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _backups,
      builder: (context, _) {
        final settings = _backups.settings;
        final entries = _backups.entries;
        final failure = _backups.failure;
        final today = _backups.store.today;
        final newest = entries?.firstOrNull;
        return ShellPage(
          title: l10n.autoBackupTitle,
          backLabel: l10n.settings,
          intro: l10n.autoBackupIntro,
          children: [
            AppFormSection(
              footer: settings.enabled ? l10n.autoBackupFooter : null,
              children: [
                AppFormRow(
                  leading: _badge(AppIcons.backups, AppHue.teal),
                  title: l10n.autoBackupSwitch,
                  trailing: AppSwitch(
                    value: settings.enabled,
                    semanticLabel: l10n.autoBackupSwitch,
                    onChanged: (on) => _update(settings.copyWith(enabled: on)),
                  ),
                ),
                if (settings.enabled) ...[
                  AppFormChoiceRow<BackupEvery>(
                    leading: _badge(AppIcons.clock, AppHue.blue),
                    title: l10n.autoBackupEvery,
                    value: settings.every,
                    options: {
                      for (final every in BackupEvery.values)
                        every: _everyLabel(l10n, every),
                    },
                    onChanged: (every) =>
                        _update(settings.copyWith(every: every)),
                  ),
                  AppFormChoiceRow<BackupKeep>(
                    leading: _badge(AppIcons.calendarFill, AppHue.indigo),
                    title: l10n.autoBackupKeep,
                    value: settings.keep,
                    options: {
                      BackupKeep.week: l10n.autoBackupKeepWeek,
                      BackupKeep.month: l10n.autoBackupKeepMonth,
                      BackupKeep.quarter: l10n.autoBackupKeepQuarter,
                      BackupKeep.year: l10n.autoBackupKeepYear,
                    },
                    onChanged: (keep) => _update(settings.copyWith(keep: keep)),
                  ),
                ],
              ],
            ),
            AppFormSection(
              footer: switch ([
                if (newest != null)
                  l10n.autoBackupLast(_timeLabel(l10n, newest.time, today)),
                // The media store's Download folder is not private.
                if (Platform.isAndroid) l10n.autoBackupAndroidFooter,
              ]) {
                [] => null,
                final lines => lines.join('\n\n'),
              },
              children: [
                AppFormRow(
                  leading: _badge(AppIcons.folder, AppHue.blue),
                  title: l10n.autoBackupFolder,
                  subtitle: failure == null
                      ? _backups.folder.location
                      : '${l10n.autoBackupUnreachable}\n'
                            '${_backups.folder.location}',
                  alert: failure != null,
                ),
                // Android keeps them in Download/Tasks-Backups.
                if (!Platform.isAndroid)
                  AppFormRow(
                    title: l10n.autoBackupFolderPick,
                    accent: true,
                    enabled: !_busy,
                    onPressed: _chooseFolder,
                  ),
                AppFormRow(
                  title: l10n.autoBackupNow,
                  accent: true,
                  enabled: !_busy,
                  onPressed: () => _backUpNow(l10n),
                ),
              ],
            ),
            AppFormSection(
              header: l10n.restore,
              footer: l10n.restoreFooter,
              children: [
                if (entries != null && entries.isEmpty)
                  AppFormRow(title: l10n.autoBackupNone),
                for (final entry
                    in entries?.take(_shownBackups) ?? const <BackupEntry>[])
                  AppFormRow(
                    title: _timeLabel(l10n, entry.time, today),
                    subtitle: entry.beforeRestore
                        ? l10n.backupBeforeRestore
                        : null,
                    chevron: true,
                    enabled: !_busy,
                    onPressed: () => _open(l10n, entry),
                  ),
                if (entries != null && entries.length > _shownBackups)
                  AppFormRow(
                    title: l10n.restoreMore(entries.length - _shownBackups),
                  ),
                AppFormRow(
                  title: l10n.restoreFromFile,
                  accent: true,
                  enabled: !_busy,
                  onPressed: () => _openFile(l10n),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// What restoring [contents] changes, and the button that does it. Worked
/// out again on every change of the tasks, so it stays true while open.
class _RestorePage extends StatefulWidget {
  const _RestorePage({
    required this.backups,
    required this.contents,
    required this.time,
  });

  final AutoBackup backups;
  final BackupContents contents;
  final DateTime? time;

  @override
  State<_RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<_RestorePage> {
  bool _busy = false;

  Future<void> _restore(AppLocalizations l10n, RestorePlan plan) async {
    setState(() => _busy = true);
    try {
      await widget.backups.restore(plan);
    } on Object catch (error) {
      if (error is! BackupFolderException) debugPrint('Restore failed: $error');
      if (!mounted) return;
      setState(() => _busy = false);
      AppToastHost.show(context, message: l10n.restoreBackupFailed);
      return;
    }
    if (!mounted) return;
    final time = widget.time;
    final message = l10n.restoreDone(
      time == null ? '' : _timeLabel(l10n, time, widget.backups.store.today),
    );
    Navigator.of(context).pop();
    AppToastHost.show(context, message: message);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final backups = widget.backups;
    return ListenableBuilder(
      listenable: Listenable.merge([backups.store, ?backups.places]),
      builder: (context, _) {
        final plan = backups.planRestore(widget.contents);
        final time = widget.time;
        final lists = {
          for (final list in [...backups.store.lists, ...widget.contents.lists])
            list.id: list.name,
        };
        String title(Task task) =>
            task.title.isEmpty ? l10n.newTask : task.title;

        return ShellPage(
          title: l10n.restore,
          backLabel: l10n.autoBackupTitle,
          intro: plan.isEmpty
              ? l10n.restoreNoChange
              : l10n.restoreIntro(
                  time == null
                      ? ''
                      : _timeLabel(l10n, time, backups.store.today),
                ),
          children: [
            ..._rows(
              context,
              header: l10n.restoreListsGone,
              items: plan.listsGone,
              row: (list) => AppFormRow(
                title: list.name,
                subtitle: l10n.restoreListTasks(plan.tasksIn(list)),
              ),
            ),
            ..._rows(
              context,
              header: l10n.restoreTasksGone,
              items: plan.tasksGone,
              row: (task) =>
                  AppFormRow(title: title(task), subtitle: lists[task.listId]),
            ),
            ..._rows(
              context,
              header: l10n.restoreListsBack,
              items: plan.listsBack,
              row: (list) => AppFormRow(
                title: list.name,
                subtitle: l10n.restoreListTasks(plan.tasksIn(list)),
              ),
            ),
            ..._rows(
              context,
              header: l10n.restoreTasksBack,
              items: plan.tasksBack,
              row: (task) =>
                  AppFormRow(title: title(task), subtitle: lists[task.listId]),
            ),
            ..._rows(
              context,
              header: l10n.restoreListsChanged,
              items: plan.listsChanged,
              row: (change) => AppFormRow(
                title: change.after.name,
                subtitle: change.before.name != change.after.name
                    ? l10n.restoreRenamed(change.before.name)
                    : l10n.restoreLooks,
              ),
            ),
            ..._rows(
              context,
              header: l10n.restoreTasksChanged,
              items: plan.tasksChanged,
              footer: plan.reordered == 0
                  ? null
                  : l10n.restoreReordered(plan.reordered),
              row: (change) => AppFormRow(
                title: title(change.after),
                subtitle: _aspects(l10n, change),
              ),
            ),
            if (plan.tasksChanged.isEmpty && plan.reordered > 0)
              AppFormSection(
                header: l10n.restoreTasksChanged,
                children: [
                  AppFormRow(title: l10n.restoreReordered(plan.reordered)),
                ],
              ),
            ..._rows(
              context,
              header: l10n.restorePlacesGone,
              items: plan.placesGone,
              row: (place) => AppFormRow(title: place.name),
            ),
            ..._rows(
              context,
              header: l10n.restorePlacesBack,
              items: plan.placesBack,
              row: (place) => AppFormRow(title: place.name),
            ),
            ..._rows(
              context,
              header: l10n.restorePlacesChanged,
              items: plan.placesChanged,
              row: (place) => AppFormRow(title: place.name),
            ),
            AppFormSection(
              children: [
                AppFormRow(
                  title: l10n.restoreConfirm,
                  destructive: true,
                  enabled: !_busy && !plan.isEmpty,
                  onPressed: () => _restore(l10n, plan),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  String _aspects(AppLocalizations l10n, TaskChange change) => [
    for (final aspect in change.aspects)
      switch (aspect) {
        TaskAspect.title => l10n.restoreRenamed(
          change.before.title.isEmpty ? l10n.newTask : change.before.title,
        ),
        TaskAspect.notes => l10n.restoreAspectNotes,
        TaskAspect.date => l10n.restoreAspectDate,
        TaskAspect.priority => l10n.restoreAspectPriority,
        TaskAspect.reopened => l10n.restoreAspectReopened,
        TaskAspect.completed => l10n.restoreAspectCompleted,
        TaskAspect.list => l10n.restoreAspectList,
        TaskAspect.parent => l10n.restoreAspectParent,
        TaskAspect.attachments => l10n.restoreAspectAttachments,
        TaskAspect.location => l10n.restoreAspectLocation,
        TaskAspect.repeat => l10n.restoreAspectRepeat,
        TaskAspect.hidden => l10n.restoreAspectHidden,
      },
  ].join(' · ');
}

/// A section of [items], none if there are none; a long one ends in a row
/// with how many more there are.
List<Widget> _rows<T>(
  BuildContext context, {
  required String header,
  required List<T> items,
  required Widget Function(T item) row,
  String? footer,
}) {
  if (items.isEmpty) return const [];
  const shown = 200;
  return [
    AppFormSection(
      header: '$header (${items.length})',
      footer: footer,
      children: [
        for (final item in items.take(shown)) row(item),
        if (items.length > shown)
          AppFormRow(
            title: AppLocalizations.of(
              context,
            ).restoreMore(items.length - shown),
          ),
      ],
    ),
  ];
}

Widget _badge(IconData icon, AppHue hue) => Builder(
  builder: (context) => AppIconBadge(
    icon: icon,
    accent: context.tokens.colors.hue(hue),
    square: true,
  ),
);
