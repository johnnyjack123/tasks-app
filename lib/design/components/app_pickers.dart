import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTheme,
        CupertinoTextThemeData;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show
        CalendarDatePicker,
        ColorScheme,
        DateUtils,
        Dialog,
        MaterialLocalizations,
        TextButton,
        Theme,
        ThemeData,
        showDialog;

import '../theme/app_haptics.dart';
import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/app_icons.dart';
import 'app_calendar.dart';
import 'app_popover.dart';
import 'app_pressable.dart';
import 'app_text_inputs.dart' show formatTimeOfDay;

/// Asks for a day. Null if cancelled.
///
/// With touch in a compact Material dialog, only the month grid and its
/// buttons, as Google's apps ask for a day; on a desktop in [AppCalendar],
/// floating below the widget of [context] (the button pressed), where a
/// click on a day takes it.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  DateTime? today,
  AppAccent? accent,
}) {
  final tokens = context.tokens;
  if (!tokens.isTouchPlatform) {
    final localizations = MaterialLocalizations.of(context);
    return showAppPopover<DateTime>(
      context,
      // The month grid takes the width it is given; here, as wide as in
      // the details.
      builder: (context, close) => Padding(
        padding: EdgeInsets.all(tokens.spacing.sm),
        child: SizedBox(
          width: tokens.metrics.inspectorWidth - 4 * tokens.spacing.lg,
          child: AppCalendar(
            selected: initial,
            today: today ?? DateUtils.dateOnly(DateTime.now()),
            onSelected: close,
            previousMonthLabel: localizations.previousMonthTooltip,
            nextMonthLabel: localizations.nextMonthTooltip,
          ),
        ),
      ),
    );
  }
  final theme = _materialTheme(context, accent);
  return showDialog<DateTime>(
    context: context,
    builder: (context) => Theme(
      data: theme,
      child: _CompactDateDialog(
        initial: initial,
        first: first,
        last: last,
        today: today,
      ),
    ),
  );
}

/// Asks for a time of day. Null if cancelled.
///
/// With touch in a compact dialog with a wheel for the hours and one for
/// the minutes, turned with a finger and no keyboard; on a desktop in an
/// [AppTimeList] floating below the widget of [context].
Future<Duration?> showAppTimePicker(
  BuildContext context, {
  required Duration initial,
  AppAccent? accent,
}) {
  final tokens = context.tokens;
  if (!tokens.isTouchPlatform) {
    return showAppPopover<Duration>(
      context,
      builder: (context, close) =>
          _PopoverTimeList(initial: initial, onSelected: close),
    );
  }
  final theme = _materialTheme(context, accent);
  return showDialog<Duration>(
    context: context,
    builder: (context) => Theme(
      data: theme,
      child: _CompactTimeDialog(initial: initial),
    ),
  );
}

/// Width of the compact dialogs: seven day cells a finger wide, without
/// the full-width look of Material's large pickers on a phone.
const double _compactDialogWidth = 312;

class _CompactDateDialog extends StatefulWidget {
  const _CompactDateDialog({
    required this.initial,
    required this.first,
    required this.last,
    required this.today,
  });

  final DateTime initial;
  final DateTime first;
  final DateTime last;
  final DateTime? today;

  @override
  State<_CompactDateDialog> createState() => _CompactDateDialogState();
}

class _CompactDateDialogState extends State<_CompactDateDialog> {
  late DateTime _picked = DateUtils.dateOnly(widget.initial);

  @override
  Widget build(BuildContext context) {
    return _CompactDialog(
      onDone: () => Navigator.of(context).pop(_picked),
      child: CalendarDatePicker(
        initialDate: _picked,
        firstDate: widget.first,
        lastDate: widget.last,
        currentDate: widget.today,
        onDateChanged: (day) => setState(() => _picked = day),
      ),
    );
  }
}

class _CompactTimeDialog extends StatefulWidget {
  const _CompactTimeDialog({required this.initial});

  final Duration initial;

  @override
  State<_CompactTimeDialog> createState() => _CompactTimeDialogState();
}

class _CompactTimeDialogState extends State<_CompactTimeDialog> {
  late Duration _picked = widget.initial;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final typography = tokens.typography;
    final spacing = tokens.spacing;
    final cupertino = CupertinoTheme.of(context);
    return _CompactDialog(
      onDone: () => Navigator.of(context).pop(_picked),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.md),
        child: SizedBox(
          height: tokens.metrics.minTouchTarget * 4,
          child: CupertinoTheme(
            data: cupertino.copyWith(
              textTheme: CupertinoTextThemeData(
                dateTimePickerTextStyle: typography.title.copyWith(
                  color: colors.textPrimary,
                  fontFeatures: typography.metric.fontFeatures,
                ),
              ),
            ),
            child: CupertinoDatePicker(
              mode: CupertinoDatePickerMode.time,
              // The app writes times as 24-hour everywhere.
              use24hFormat: true,
              initialDateTime: DateTime(
                2000,
                1,
                1,
                widget.initial.inHours % 24,
                widget.initial.inMinutes % 60,
              ),
              onDateTimeChanged: (time) {
                _picked = Duration(hours: time.hour, minutes: time.minute);
                // A step for every value passing the middle, as the wheel
                // already gives on iOS by itself.
                if (defaultTargetPlatform != TargetPlatform.iOS) {
                  unawaited(AppHaptics.tick());
                }
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A narrow Material dialog: [child] above Cancel and OK.
class _CompactDialog extends StatelessWidget {
  const _CompactDialog({required this.child, required this.onDone});

  final Widget child;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final spacing = context.tokens.spacing;
    return Dialog(
      child: SizedBox(
        width: _compactDialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(top: spacing.sm),
              child: child,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                spacing.sm,
                0,
                spacing.sm,
                spacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(localizations.cancelButtonLabel),
                  ),
                  TextButton(
                    onPressed: onDone,
                    child: Text(localizations.okButtonLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Material's colours and type from the app's tokens, so the dialogs look
/// like Google's but in the app's accent, font and light or dark.
ThemeData _materialTheme(BuildContext context, AppAccent? accent) {
  final tokens = context.tokens;
  final colors = tokens.colors;
  final tint = accent ?? colors.accent;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: tint.fill,
        brightness: colors.brightness,
      ).copyWith(
        primary: tint.fill,
        onPrimary: tint.onFill,
        surface: colors.surfaceOverlay,
        onSurface: colors.textPrimary,
        onSurfaceVariant: colors.textSecondary,
      );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: tokens.typography.body.fontFamily,
    // The picker's buttons take finger-sized targets on phones.
    platform: tokens.platform,
  );
}

/// Times of day to pick from, a [step] apart, as desktop calendars offer
/// them: a short list to scroll or click through, without a dial or
/// arrows to step through every minute.
///
/// [selected] is ticked and is in the list even off the steps; the list
/// opens with [highlighted] (or else [selected]) in its middle, and keeps
/// [highlighted] in view as it changes, e.g. by arrow keys in a field that
/// drives the list.
class AppTimeList extends StatefulWidget {
  const AppTimeList({
    super.key,
    required this.selected,
    required this.onSelected,
    this.highlighted,
    this.step = const Duration(minutes: 15),
  });

  final Duration? selected;
  final Duration? highlighted;
  final ValueChanged<Duration> onSelected;
  final Duration step;

  /// The times [AppTimeList] offers for [step], with [selected] among them.
  static List<Duration> timesFor(Duration step, Duration? selected) {
    final minutes = step.inMinutes.clamp(1, Duration.minutesPerDay);
    final times = [
      for (var m = 0; m < Duration.minutesPerDay; m += minutes)
        Duration(minutes: m),
    ];
    if (selected != null && !times.contains(selected)) {
      times
        ..add(selected)
        ..sort();
    }
    return times;
  }

  /// The time in [times] closest to [time].
  static Duration nearest(List<Duration> times, Duration time) {
    var best = times.first;
    for (final candidate in times) {
      if ((candidate - time).abs() < (best - time).abs()) best = candidate;
    }
    return best;
  }

  @override
  State<AppTimeList> createState() => _AppTimeListState();
}

class _AppTimeListState extends State<AppTimeList> {
  /// Rows shown at once; the list scrolls through the rest.
  static const _visibleRows = 7;

  ScrollController? _scroll;

  List<Duration> get _times =>
      AppTimeList.timesFor(widget.step, widget.selected);

  double get _rowHeight {
    final tokens = context.tokens;
    return tokens.isTouchPlatform
        ? tokens.metrics.minTouchTarget
        : tokens.metrics.menuItemHeight;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scroll != null) return;
    final times = _times;
    final focus = widget.highlighted ?? widget.selected;
    final index = focus == null
        ? 0
        : times.indexOf(AppTimeList.nearest(times, focus));
    final row = _rowHeight;
    _scroll = ScrollController(
      initialScrollOffset: ((index - _visibleRows ~/ 2) * row).clamp(
        0,
        (times.length - _visibleRows) * row,
      ),
    );
  }

  @override
  void didUpdateWidget(AppTimeList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final highlighted = widget.highlighted;
    if (highlighted == null || highlighted == oldWidget.highlighted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(highlighted));
  }

  void _reveal(Duration time) {
    final scroll = _scroll;
    if (!mounted || scroll == null || !scroll.hasClients) return;
    final times = _times;
    final row = _rowHeight;
    final top = times.indexOf(AppTimeList.nearest(times, time)) * row;
    final position = scroll.position;
    if (top < position.pixels) {
      scroll.jumpTo(top);
    } else if (top + row > position.pixels + position.viewportDimension) {
      scroll.jumpTo(top + row - position.viewportDimension);
    }
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final times = _times;
    final row = _rowHeight;
    final style = typography.body.copyWith(
      fontFeatures: typography.metric.fontFeatures,
    );
    final textWidth = (TextPainter(
      text: TextSpan(text: '00:00', style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout()).width;
    final highlighted = widget.highlighted;

    return SizedBox(
      width: textWidth + 2 * spacing.sm + spacing.md + tokens.metrics.iconSize,
      height: row * _visibleRows,
      child: ListView.builder(
        controller: _scroll,
        itemExtent: row,
        itemCount: times.length,
        itemBuilder: (context, index) {
          final time = times[index];
          final checked = time == widget.selected;
          return AppPressable(
            onPressed: () => widget.onSelected(time),
            selected: checked,
            showFocusRing: false,
            enlargeHitTarget: false,
            semanticLabel: formatTimeOfDay(time),
            focusRingRadius: BorderRadius.circular(tokens.radii.sm),
            builder: (context, state) {
              // As in a menu: the accent marks the row under the pointer or
              // the one the keys have reached.
              final lit = state.hovered || time == highlighted;
              final foreground = lit
                  ? colors.accent.onFill
                  : colors.textPrimary;
              return Container(
                padding: EdgeInsets.symmetric(horizontal: spacing.sm),
                decoration: BoxDecoration(
                  color: lit ? colors.accent.fill : null,
                  borderRadius: BorderRadius.circular(tokens.radii.sm),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: ExcludeSemantics(
                        child: Text(
                          formatTimeOfDay(time),
                          style: style.copyWith(color: foreground),
                        ),
                      ),
                    ),
                    if (checked)
                      Icon(
                        AppIcons.check,
                        size: tokens.metrics.iconSize,
                        color: lit ? colors.accent.onFill : colors.accentText,
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// [AppTimeList] on its own in a popover: the arrow keys move through it
/// and Enter takes the time reached.
class _PopoverTimeList extends StatefulWidget {
  const _PopoverTimeList({required this.initial, required this.onSelected});

  final Duration initial;
  final ValueChanged<Duration> onSelected;

  @override
  State<_PopoverTimeList> createState() => _PopoverTimeListState();
}

class _PopoverTimeListState extends State<_PopoverTimeList> {
  late Duration _highlighted = widget.initial;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final times = AppTimeList.timesFor(
      const Duration(minutes: 15),
      widget.initial,
    );
    final index = times.indexOf(AppTimeList.nearest(times, _highlighted));
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final next = key == LogicalKeyboardKey.arrowDown ? index + 1 : index - 1;
      setState(() => _highlighted = times[next.clamp(0, times.length - 1)]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      widget.onSelected(times[index]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: AppTimeList(
        selected: widget.initial,
        highlighted: _highlighted,
        onSelected: widget.onSelected,
      ),
    );
  }
}
