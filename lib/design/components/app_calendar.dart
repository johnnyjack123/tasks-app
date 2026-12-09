import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';
import '../tokens/app_icons.dart';
import 'app_buttons.dart';
import 'app_pressable.dart';

/// Month grid for picking a calendar date.
///
/// Week start and day names follow the current locale (Monday in German).
class AppCalendar extends StatefulWidget {
  const AppCalendar({
    super.key,
    required this.selected,
    required this.today,
    required this.onSelected,
    required this.previousMonthLabel,
    required this.nextMonthLabel,
  });

  final DateTime? selected;
  final DateTime today;
  final ValueChanged<DateTime> onSelected;

  /// Accessible labels of the month navigation buttons; passed in because the
  /// design system has no strings of its own.
  final String previousMonthLabel;
  final String nextMonthLabel;

  @override
  State<AppCalendar> createState() => _AppCalendarState();
}

class _AppCalendarState extends State<AppCalendar> {
  late DateTime _month = _firstOfMonth(widget.selected ?? widget.today);

  static DateTime _firstOfMonth(DateTime d) => DateTime(d.year, d.month);

  @override
  void didUpdateWidget(AppCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = widget.selected;
    if (selected != null && selected != oldWidget.selected) {
      _month = _firstOfMonth(selected);
    }
  }

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final typography = tokens.typography;
    final cell = tokens.metrics.calendarCellSize;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final symbols = DateFormat('E', locale).dateSymbols;

    // intl counts the first day of the week from Monday = 0; DateTime counts
    // weekdays from Monday = 1.
    final firstWeekday = symbols.FIRSTDAYOFWEEK;
    final leading = (_month.weekday - 1 - firstWeekday) % 7;
    final gridStart = DateTime(_month.year, _month.month, 1 - leading);

    String weekdayName(int column) {
      // STANDALONENARROWWEEKDAYS starts with Sunday.
      final mondayBased = (firstWeekday + column) % 7;
      return symbols.STANDALONENARROWWEEKDAYS[(mondayBased + 1) % 7];
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat.yMMMM(locale).format(_month),
                style: typography.headline.copyWith(color: colors.textPrimary),
              ),
            ),
            AppIconButton(
              icon: AppIcons.chevronLeft,
              semanticLabel: widget.previousMonthLabel,
              onPressed: () => _shiftMonth(-1),
            ),
            AppIconButton(
              icon: AppIcons.chevronRight,
              semanticLabel: widget.nextMonthLabel,
              onPressed: () => _shiftMonth(1),
            ),
          ],
        ),
        SizedBox(height: tokens.spacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var column = 0; column < 7; column++)
              SizedBox(
                width: cell,
                child: ExcludeSemantics(
                  child: Text(
                    weekdayName(column),
                    textAlign: TextAlign.center,
                    style: typography.captionEmphasis.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (var week = 0; week < 6; week++)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var day = 0; day < 7; day++)
                _DayCell(
                  date: DateTime(
                    gridStart.year,
                    gridStart.month,
                    gridStart.day + week * 7 + day,
                  ),
                  month: _month,
                  today: widget.today,
                  selected: widget.selected,
                  locale: locale,
                  onSelected: widget.onSelected,
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.month,
    required this.today,
    required this.selected,
    required this.locale,
    required this.onSelected,
  });

  final DateTime date;
  final DateTime month;
  final DateTime today;
  final DateTime? selected;
  final String locale;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final size = tokens.metrics.calendarCellSize;
    final isSelected = selected != null && _isSameDay(date, selected);
    final isToday = _isSameDay(date, today);
    final inMonth = date.month == month.month;

    return AppPressable(
      onPressed: () => onSelected(date),
      selected: isSelected,
      semanticLabel: DateFormat.yMMMMEEEEd(locale).format(date),
      enlargeHitTarget: false,
      focusRingRadius: BorderRadius.circular(size),
      builder: (context, state) {
        final background = isSelected
            ? colors.accent.fill
            : state.pressed
            ? colors.fillPressed
            : state.hovered
            ? colors.fillHover
            : null;
        final foreground = isSelected
            ? colors.accent.onFill
            : isToday
            ? colors.accentText
            : inMonth
            ? colors.textPrimary
            : colors.textPlaceholder;
        final style = isToday || isSelected
            ? tokens.typography.bodyEmphasis
            : tokens.typography.body;
        return AnimatedContainer(
          duration: tokens.motion.quick,
          curve: tokens.motion.standardCurve,
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: background, shape: BoxShape.circle),
          child: Text('${date.day}', style: style.copyWith(color: foreground)),
        );
      },
    );
  }
}

bool _isSameDay(DateTime? a, DateTime? b) =>
    a != null &&
    b != null &&
    a.year == b.year &&
    a.month == b.month &&
    a.day == b.day;
