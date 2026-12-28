/// A small, lossless reader and writer for iCalendar (RFC 5545).
///
/// Lossless means a parsed calendar writes back with every property, value
/// and parameter it had, in order; only line folding may differ. The sync
/// relies on this to keep what other apps store in a task (alarms,
/// categories, attachments, …) when this app saves its own fields.
library;

import 'dart:convert';

/// One content line: `NAME;PARAM=value:value`.
class IcsProperty {
  IcsProperty(String name, this.value, [Map<String, String>? params])
    : name = name.toUpperCase(),
      params = params ?? {};

  /// Upper case, as iCalendar names are case-insensitive.
  final String name;

  /// Parameter values as written, quotes included, keyed by upper-case
  /// name. Use [param] for the plain value.
  final Map<String, String> params;

  /// The raw value; TEXT values are still escaped (see [unescapeText]).
  String value;

  /// The plain value of parameter [name], without quotes.
  String? param(String name) {
    final raw = params[name.toUpperCase()];
    if (raw == null) return null;
    return raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')
        ? raw.substring(1, raw.length - 1)
        : raw;
  }

  /// The value as text, for TEXT properties such as SUMMARY.
  String get text => unescapeText(value);

  String _write() {
    final buffer = StringBuffer(name);
    for (final MapEntry(:key, :value) in params.entries) {
      buffer.write(';$key=$value');
    }
    buffer.write(':$value');
    return buffer.toString();
  }
}

/// A component such as VCALENDAR, VTODO or VALARM.
class IcsComponent {
  IcsComponent(
    String name, {
    List<IcsProperty>? properties,
    List<IcsComponent>? components,
  }) : name = name.toUpperCase(),
       properties = properties ?? [],
       components = components ?? [];

  final String name;
  final List<IcsProperty> properties;
  final List<IcsComponent> components;

  IcsProperty? property(String name) {
    final upper = name.toUpperCase();
    for (final property in properties) {
      if (property.name == upper) return property;
    }
    return null;
  }

  Iterable<IcsProperty> all(String name) {
    final upper = name.toUpperCase();
    return properties.where((p) => p.name == upper);
  }

  IcsComponent? component(String name) {
    final upper = name.toUpperCase();
    for (final component in components) {
      if (component.name == upper) return component;
    }
    return null;
  }

  /// Sets [name] to [value], in the place of its first occurrence so the
  /// text stays stable, dropping any further occurrences.
  void set(String name, String value, {Map<String, String>? params}) {
    final upper = name.toUpperCase();
    final index = properties.indexWhere((p) => p.name == upper);
    final property = IcsProperty(upper, value, params);
    if (index < 0) {
      properties.add(property);
      return;
    }
    properties[index] = property;
    for (var i = properties.length - 1; i > index; i--) {
      if (properties[i].name == upper) properties.removeAt(i);
    }
  }

  void setText(String name, String text) => set(name, escapeText(text));

  void remove(String name) {
    final upper = name.toUpperCase();
    properties.removeWhere((p) => p.name == upper);
  }

  /// Parses the first top-level component of [text].
  ///
  /// Throws [FormatException] if there is none or it is not closed.
  static IcsComponent parse(String text) {
    final stack = <IcsComponent>[];
    IcsComponent? root;
    for (final line in _unfold(text)) {
      if (line.isEmpty) continue;
      final property = _parseLine(line);
      if (property.name == 'BEGIN') {
        final component = IcsComponent(property.value);
        if (stack.isEmpty) {
          if (root != null) break;
          root = component;
        } else {
          stack.last.components.add(component);
        }
        stack.add(component);
      } else if (property.name == 'END') {
        if (stack.isEmpty || stack.last.name != property.value.toUpperCase()) {
          throw FormatException('Unbalanced END:${property.value}');
        }
        stack.removeLast();
        if (stack.isEmpty) break;
      } else if (stack.isNotEmpty) {
        stack.last.properties.add(property);
      }
    }
    if (root == null || stack.isNotEmpty) {
      throw const FormatException('No complete iCalendar component');
    }
    return root;
  }

  /// The component as iCalendar text: CRLF line ends, lines folded at 75
  /// octets as RFC 5545 §3.1 requires.
  String write() {
    final buffer = StringBuffer();
    void writeComponent(IcsComponent component) {
      _writeFolded(buffer, 'BEGIN:${component.name}');
      for (final property in component.properties) {
        _writeFolded(buffer, property._write());
      }
      component.components.forEach(writeComponent);
      _writeFolded(buffer, 'END:${component.name}');
    }

    writeComponent(this);
    return buffer.toString();
  }
}

/// RFC 5545 §3.3.11: backslash escapes in TEXT values.
String unescapeText(String value) {
  if (!value.contains(r'\')) return value;
  final buffer = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    final char = value[i];
    if (char == r'\' && i + 1 < value.length) {
      final next = value[++i];
      buffer.write(next == 'n' || next == 'N' ? '\n' : next);
    } else {
      buffer.write(char);
    }
  }
  return buffer.toString();
}

String escapeText(String text) => text
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll('\n', r'\n');

/// Quotes a parameter value when it holds a character that would end it.
String quoteParam(String value) =>
    value.contains(RegExp('[:;,]')) ? '"$value"' : value;

/// Joins folded lines: a line starting with a space or tab continues the
/// previous one (RFC 5545 §3.1).
List<String> _unfold(String text) {
  final lines = <String>[];
  // One buffer per line: adding each piece to a string copied the whole
  // line every time, which took minutes for an inline file of a few MB.
  StringBuffer? line;
  for (final raw in text.split(RegExp(r'\r\n|\n|\r'))) {
    if ((raw.startsWith(' ') || raw.startsWith('\t')) && line != null) {
      line.write(raw.substring(1));
    } else {
      if (line != null) lines.add(line.toString());
      line = StringBuffer(raw);
    }
  }
  if (line != null) lines.add(line.toString());
  return lines;
}

IcsProperty _parseLine(String line) {
  // The name ends at the first ';' or ':'; parameter values may contain
  // either inside quotes, and the value may contain anything.
  var i = 0;
  while (i < line.length && line[i] != ';' && line[i] != ':') {
    i++;
  }
  final name = line.substring(0, i);
  final params = <String, String>{};
  while (i < line.length && line[i] == ';') {
    final start = ++i;
    var quoted = false;
    while (i < line.length && (quoted || (line[i] != ';' && line[i] != ':'))) {
      if (line[i] == '"') quoted = !quoted;
      i++;
    }
    final param = line.substring(start, i);
    final eq = param.indexOf('=');
    if (eq > 0) {
      params[param.substring(0, eq).toUpperCase()] = param.substring(eq + 1);
    }
  }
  final value = i < line.length ? line.substring(i + 1) : '';
  return IcsProperty(name, value, params);
}

void _writeFolded(StringBuffer buffer, String line) {
  const limit = 75;
  final bytes = utf8.encode(line);
  if (bytes.length <= limit) {
    buffer
      ..write(line)
      ..write('\r\n');
    return;
  }
  // Fold by octets without splitting a UTF-8 sequence: continuation bytes
  // look like 10xxxxxx.
  var start = 0;
  var first = true;
  while (start < bytes.length) {
    final room = first ? limit : limit - 1;
    var end = start + room;
    if (end >= bytes.length) {
      end = bytes.length;
    } else {
      while (end > start && (bytes[end] & 0xC0) == 0x80) {
        end--;
      }
    }
    if (!first) buffer.write(' ');
    buffer
      ..write(utf8.decode(bytes.sublist(start, end)))
      ..write('\r\n');
    start = end;
    first = false;
  }
}
