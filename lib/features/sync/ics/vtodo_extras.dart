/// Attachments and location reminders in a VTODO: the parts other apps
/// write too, so they are read from and written as those apps do.
library;

import '../../tasks/domain/models.dart';
import 'ics.dart';
import 'vtodo.dart' show formatUtc;

/// The ATTACH properties that link to a file (RFC 5545 §3.8.1.1), in order.
/// Inline (BINARY) attachments are left to [writeAttachments] to keep.
List<Attachment> attachmentsOf(IcsComponent todo) {
  final attachments = <Attachment>[];
  for (final property in todo.all('ATTACH')) {
    if (property.param('VALUE')?.toUpperCase() == 'BINARY') continue;
    final url = Uri.tryParse(property.value.trim());
    if (url == null || !(url.isScheme('https') || url.isScheme('http'))) {
      continue;
    }
    // FILENAME and SIZE: RFC 8607 (managed attachments), which Nextcloud
    // and Apple write.
    final name = property.param('FILENAME') ?? _lastSegment(url) ?? url.host;
    attachments.add(
      Attachment(
        name: safeFileName(name),
        url: url,
        mimeType: property.param('FMTTYPE'),
        size: int.tryParse(property.param('SIZE') ?? ''),
      ),
    );
  }
  return attachments;
}

/// The last part of [url]'s path; null if it has none or cannot be decoded
/// (an escape that is not UTF-8, which another app may write).
String? _lastSegment(Uri url) {
  try {
    final segments = url.pathSegments.where((s) => s.isNotEmpty);
    return segments.isEmpty ? null : segments.last;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

/// Replaces the linked attachments of [todo] with the uploaded ones of
/// [attachments]; inline attachments of other apps stay.
void writeAttachments(IcsComponent todo, List<Attachment> attachments) {
  todo.properties.removeWhere(
    (p) => p.name == 'ATTACH' && p.param('VALUE')?.toUpperCase() != 'BINARY',
  );
  for (final attachment in attachments) {
    final url = attachment.url;
    if (url == null) continue;
    todo.properties.add(
      IcsProperty('ATTACH', url.toString(), {
        'FMTTYPE': ?attachment.mimeType,
        'FILENAME': paramValue(attachment.name),
        if (attachment.size case final size?) 'SIZE': '$size',
      }),
    );
  }
}

/// The location reminder Apple Reminders stores: a VALARM with
/// X-APPLE-PROXIMITY and X-APPLE-STRUCTURED-LOCATION.
TaskLocation? locationOf(IcsComponent todo) {
  for (final alarm in todo.components.where((c) => c.name == 'VALARM')) {
    final proximity = alarm.property('X-APPLE-PROXIMITY')?.value.trim();
    final place = alarm.property('X-APPLE-STRUCTURED-LOCATION');
    if (proximity == null || place == null) continue;
    final geo = RegExp(
      r'^geo:(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)',
    ).firstMatch(place.value.trim());
    if (geo == null) continue;
    final location = TaskLocation(
      title: place.param('X-TITLE') ?? '',
      latitude: double.parse(geo.group(1)!),
      longitude: double.parse(geo.group(2)!),
      radius: TaskLocation.usableRadius(
        double.tryParse(place.param('X-APPLE-RADIUS') ?? ''),
      ),
      trigger: proximity.toUpperCase() == 'DEPART'
          ? LocationTrigger.leaving
          : LocationTrigger.arriving,
      acknowledged: _utc(alarm.property('ACKNOWLEDGED')?.value),
    );
    if (!location.onEarth) continue;
    return location;
  }
  return null;
}

/// Replaces the location alarm of [todo]; other alarms stay.
void writeLocation(IcsComponent todo, TaskLocation? location, String uid) {
  todo.components.removeWhere(
    (c) => c.name == 'VALARM' && c.property('X-APPLE-PROXIMITY') != null,
  );
  if (location == null) return;
  todo.components.add(
    IcsComponent(
      'VALARM',
      properties: [
        IcsProperty('UID', uid),
        IcsProperty('X-WR-ALARMUID', uid),
        // Apple's marker for "no time": the alarm goes off by place only.
        IcsProperty('TRIGGER', '19760401T005545Z', {'VALUE': 'DATE-TIME'}),
        IcsProperty('ACTION', 'DISPLAY'),
        IcsProperty('DESCRIPTION', 'Reminder'),
        if (location.acknowledged case final at?)
          IcsProperty('ACKNOWLEDGED', formatUtc(at)),
        IcsProperty(
          'X-APPLE-PROXIMITY',
          location.trigger == LocationTrigger.leaving ? 'DEPART' : 'ARRIVE',
        ),
        IcsProperty(
          'X-APPLE-STRUCTURED-LOCATION',
          'geo:${location.latitude},${location.longitude}',
          {
            'VALUE': 'URI',
            'X-APPLE-RADIUS': _number(location.radius),
            'X-TITLE': paramValue(location.title),
          },
        ),
      ],
    ),
  );
}

/// A parameter value as RFC 5545 §3.2 allows it: quoted when it holds
/// `;`, `:` or `,`; double quotes, which no value may contain, dropped.
String paramValue(String value) {
  final clean = value.replaceAll('"', '').replaceAll(RegExp(r'[\r\n]'), ' ');
  return RegExp('[;:,]').hasMatch(clean) ? '"$clean"' : clean;
}

/// A UTC DATE-TIME (`20261219T101500Z`), as ACKNOWLEDGED must be.
DateTime? _utc(String? value) {
  final match = RegExp(
    r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$',
  ).firstMatch(value?.trim() ?? '');
  if (match == null) return null;
  final [year, month, day, hour, minute, second] = [
    for (var group = 1; group <= 6; group++) int.parse(match.group(group)!),
  ];
  return DateTime.utc(year, month, day, hour, minute, second);
}

String _number(double value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';
