import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

void main() {
  Recurrence rule(String text) => Recurrence.tryParse(text)!;

  /// The next due date after ticking off the occurrence due on [due] on
  /// [today]; today is the due date unless given.
  DateTime? next(String text, DateTime due, {DateTime? today}) =>
      rule(text).advance(due, today ?? due)?.due;

  group('next date', () {
    test('daily, weekly, every two weeks, monthly and yearly', () {
      final wednesday = DateTime(2026, 12, 9);
      expect(next('FREQ=DAILY', wednesday), DateTime(2026, 12, 10));
      expect(next('FREQ=DAILY;INTERVAL=3', wednesday), DateTime(2026, 12, 12));
      expect(next('FREQ=WEEKLY', wednesday), DateTime(2026, 12, 16));
      expect(next('FREQ=WEEKLY;INTERVAL=2', wednesday), DateTime(2026, 12, 23));
      expect(next('FREQ=MONTHLY', wednesday), DateTime(2027, 1, 9));
      expect(next('FREQ=YEARLY', wednesday), DateTime(2027, 12, 9));
    });

    test('weekdays skip the weekend', () {
      final friday = DateTime(2026, 12, 11);
      expect(
        next('FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR', friday),
        DateTime(2026, 12, 14),
      );
      expect(
        next('FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR', friday),
        DateTime(2026, 12, 14),
      );
    });

    test('several days a week, every other week', () {
      // Monday and Thursday, every second week from the week of the 7th.
      const text = 'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH';
      expect(next(text, DateTime(2026, 12, 7)), DateTime(2026, 12, 10));
      expect(next(text, DateTime(2026, 12, 10)), DateTime(2026, 12, 21));
    });

    test(
      'monthly on the 31st skips short months; on the last day does not',
      () {
        expect(
          next('FREQ=MONTHLY', DateTime(2027, 1, 31)),
          DateTime(2027, 3, 31),
        );
        expect(
          next('FREQ=MONTHLY;BYMONTHDAY=-1', DateTime(2027, 1, 31)),
          DateTime(2027, 2, 28),
        );
      },
    );

    test('the second Tuesday and the last Friday of the month', () {
      expect(
        next('FREQ=MONTHLY;BYDAY=2TU', DateTime(2026, 12, 8)),
        DateTime(2027, 1, 12),
      );
      expect(
        next('FREQ=MONTHLY;BYDAY=-1FR', DateTime(2026, 12, 25)),
        DateTime(2027, 1, 29),
      );
    });

    test('a leap day comes back in four years', () {
      expect(next('FREQ=YEARLY', DateTime(2028, 2, 29)), DateTime(2032, 2, 29));
    });

    test('ticked off late, the task comes back after today, not for every '
        'day missed', () {
      expect(
        next('FREQ=DAILY', DateTime(2026, 12, 1), today: DateTime(2026, 12, 9)),
        DateTime(2026, 12, 10),
      );
      expect(
        next(
          'FREQ=WEEKLY',
          DateTime(2026, 11, 30),
          today: DateTime(2026, 12, 9),
        ),
        DateTime(2026, 12, 14),
      );
    });

    test('ticked off early, it moves on from its due date', () {
      expect(
        next(
          'FREQ=DAILY',
          DateTime(2026, 12, 12),
          today: DateTime(2026, 12, 9),
        ),
        DateTime(2026, 12, 13),
      );
    });

    test('across the switch to summer time', () {
      expect(next('FREQ=DAILY', DateTime(2027, 3, 27)), DateTime(2027, 3, 28));
      expect(next('FREQ=DAILY', DateTime(2027, 3, 28)), DateTime(2027, 3, 29));
    });
  });

  group('ends', () {
    test('COUNT counts the start and goes down as the task moves on', () {
      final start = DateTime(2026, 12, 9);
      final first = rule('FREQ=DAILY;COUNT=3').advance(start, start)!;
      expect(first.due, DateTime(2026, 12, 10));
      expect(first.rule.rule, 'FREQ=DAILY;COUNT=2');
      final second = first.rule.advance(first.due, first.due)!;
      expect(second.rule.rule, 'FREQ=DAILY;COUNT=1');
      expect(second.rule.advance(second.due, second.due), isNull);
    });

    test('skipped days count, too', () {
      final moved = rule(
        'FREQ=DAILY;COUNT=5',
      ).advance(DateTime(2026, 12, 1), DateTime(2026, 12, 3))!;
      expect(moved.due, DateTime(2026, 12, 4));
      expect(moved.rule.rule, 'FREQ=DAILY;COUNT=2');
    });

    test('UNTIL includes its day', () {
      const text = 'FREQ=DAILY;UNTIL=20261210T225959Z';
      expect(next(text, DateTime(2026, 12, 9)), DateTime(2026, 12, 10));
      expect(next(text, DateTime(2026, 12, 10)), isNull);
    });
  });

  group('rules', () {
    test('keep the text of other apps, parts in their order', () {
      final r = rule('freq=weekly;wkst=su;byday=mo');
      expect(r.rule, 'FREQ=WEEKLY;WKST=SU;BYDAY=MO');
      expect(r.isSupported, isTrue);
    });

    test('the app cannot follow are kept, but do not move on', () {
      for (final text in [
        'FREQ=HOURLY',
        'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
        'FREQ=YEARLY;BYWEEKNO=20',
        'FREQ=WEEKLY;BYDAY=1MO',
      ]) {
        final r = rule(text);
        expect(r.isSupported, isFalse, reason: text);
        expect(r.advance(DateTime(2026, 12, 9), DateTime(2026, 12, 9)), isNull);
      }
    });

    test('without a frequency are none', () {
      expect(Recurrence.tryParse(''), isNull);
      expect(Recurrence.tryParse('INTERVAL=2'), isNull);
    });

    test('presets read back as themselves', () {
      final wednesday = DateTime(2026, 12, 9);
      for (final preset in RepeatPreset.values) {
        expect(
          Recurrence.preset(preset).presetFor(wednesday),
          preset,
          reason: preset.name,
        );
      }
      expect(
        rule('FREQ=WEEKLY;BYDAY=WE').presetFor(wednesday),
        RepeatPreset.weekly,
      );
      expect(rule('FREQ=WEEKLY;BYDAY=MO').presetFor(wednesday), isNull);
      expect(rule('FREQ=DAILY;COUNT=3').presetFor(wednesday), isNull);
      expect(rule('FREQ=DAILY;INTERVAL=3').presetFor(wednesday), isNull);
    });

    test('weekdays picked on a Saturday start on Monday', () {
      expect(
        Recurrence.preset(
          RepeatPreset.weekdays,
        ).firstOnOrAfter(DateTime(2026, 12, 12), DateTime(2026, 12, 12)),
        DateTime(2026, 12, 14),
      );
      expect(
        Recurrence.preset(
          RepeatPreset.weekly,
        ).firstOnOrAfter(DateTime(2026, 12, 12), DateTime(2026, 12, 12)),
        DateTime(2026, 12, 12),
      );
    });

    test('that name no date at all end', () {
      expect(
        next('FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30', DateTime(2026, 12, 9)),
        isNull,
      );
    });
  });
}
