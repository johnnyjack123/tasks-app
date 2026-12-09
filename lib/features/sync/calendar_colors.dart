import '../tasks/domain/models.dart';

/// The colour each list colour has on the server, as Apple's
/// `calendar-color` property, which Nextcloud shows.
///
/// A fixed table rather than the design tokens: these values are stored on
/// the server and must not shift when the app's palette is tuned.
const calendarColors = {
  ListColor.red: 0xDE2C22,
  ListColor.orange: 0xFF9500,
  ListColor.yellow: 0xFFCC00,
  ListColor.green: 0x34C759,
  ListColor.mint: 0x00C7BE,
  ListColor.teal: 0x30B0C7,
  ListColor.cyan: 0x32ADE6,
  ListColor.blue: 0x0A6CFF,
  ListColor.indigo: 0x5856D6,
  ListColor.purple: 0x9447C8,
  ListColor.pink: 0xE0264B,
  ListColor.brown: 0x8E6E48,
  ListColor.graphite: 0x5E5E63,
};

/// `#RRGGBB`, the form every CalDAV client reads.
String calendarColorOf(ListColor color) =>
    '#${calendarColors[color]!.toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// The list colour closest to a calendar colour (`#RRGGBB` or
/// `#RRGGBBAA`); null if [hex] is not one.
ListColor? listColorOf(String? hex) {
  final match = RegExp(
    r'^#?([0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?$',
  ).firstMatch(hex?.trim() ?? '');
  if (match == null) return null;
  final rgb = int.parse(match.group(1)!, radix: 16);
  int channel(int value, int shift) => (value >> shift) & 0xFF;

  ListColor? best;
  var bestDistance = double.infinity;
  for (final MapEntry(key: color, value: value) in calendarColors.entries) {
    // Weighted for the eye's sensitivity, which is enough to pick a swatch.
    final dr = channel(rgb, 16) - channel(value, 16);
    final dg = channel(rgb, 8) - channel(value, 8);
    final db = channel(rgb, 0) - channel(value, 0);
    final distance = 2.0 * dr * dr + 4.0 * dg * dg + 3.0 * db * db;
    if (distance < bestDistance) {
      bestDistance = distance;
      best = color;
    }
  }
  return best;
}
