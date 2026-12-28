import 'dart:convert';

/// A file that belongs to a task.
///
/// The file itself lives in the user's Nextcloud; the task keeps only its
/// [url], which syncs as an iCalendar ATTACH property. Until the upload is
/// done, [pendingPath] holds a copy on this device and [url] is null; such
/// an attachment is not synced yet.
class Attachment {
  const Attachment({
    required this.name,
    this.url,
    this.pendingPath,
    this.mimeType,
    this.size,
  }) : assert(url != null || pendingPath != null);

  factory Attachment.fromJson(Map<String, Object?> json) => Attachment(
    name: json['name'] as String,
    url: switch (json['url']) {
      final String url => Uri.parse(url),
      _ => null,
    },
    pendingPath: json['pending'] as String?,
    mimeType: json['type'] as String?,
    size: json['size'] as int?,
  );

  final String name;
  final Uri? url;
  final String? pendingPath;
  final String? mimeType;

  /// In bytes.
  final int? size;

  bool get isUploaded => url != null;

  bool get isImage => switch (mimeType) {
    'image/png' || 'image/jpeg' || 'image/gif' || 'image/webp' => true,
    'image/bmp' => true,
    _ => false,
  };

  /// What identifies the attachment in a task: its URL once uploaded,
  /// the local copy before.
  String get key => url?.toString() ?? pendingPath!;

  Attachment uploaded(Uri url) =>
      Attachment(name: name, url: url, mimeType: mimeType, size: size);

  Map<String, Object?> toJson() => {
    'name': name,
    if (url != null) 'url': url.toString(),
    if (pendingPath != null) 'pending': pendingPath,
    if (mimeType != null) 'type': mimeType,
    if (size != null) 'size': size,
  };

  @override
  bool operator ==(Object other) =>
      other is Attachment &&
      other.name == name &&
      other.url == url &&
      other.pendingPath == pendingPath &&
      other.mimeType == mimeType &&
      other.size == size;

  @override
  int get hashCode => Object.hash(name, url, pendingPath, mimeType, size);
}

String? encodeAttachments(List<Attachment> attachments) => attachments.isEmpty
    ? null
    : jsonEncode([for (final a in attachments) a.toJson()]);

List<Attachment> decodeAttachments(String? text) {
  if (text == null || text.isEmpty) return const [];
  return [
    for (final item in (jsonDecode(text) as List).cast<Map<String, Object?>>())
      Attachment.fromJson(item),
  ];
}

/// [name] reduced to a plain file name, safe to put into a path here.
///
/// The name of an attachment comes from the server, another app or a
/// backup file, and becomes part of the path of its copy on this device: a
/// name like `..\..\Startup\x.bat` would otherwise be written outside
/// the cache. Only the last part after a slash or backslash is kept,
/// characters Windows refuses become `_`, and a device name such as `CON`
/// gets a `_` in front.
String safeFileName(String name) {
  var base = name.split(RegExp(r'[/\\]')).last;
  base = base.replaceAll(RegExp(r'[\x00-\x1f\x7f<>:"|?*]'), '_');
  // Windows drops trailing dots and spaces; `..` and `.` end up empty.
  base = base.replaceFirst(RegExp(r'[. ]+$'), '').trimLeft();
  if (base.isEmpty) return 'attachment';
  final stem = base.split('.').first.trimRight().toUpperCase();
  return _windowsDeviceNames.hasMatch(stem) ? '_$base' : base;
}

final _windowsDeviceNames = RegExp(
  r'^(CON|PRN|AUX|NUL|COM\d|LPT\d|CONIN\$|CONOUT\$)$',
);

/// The MIME type for a file name, for the common kinds a task gets.
String mimeTypeOf(String name) {
  final dot = name.lastIndexOf('.');
  final extension = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  return switch (extension) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'bmp' => 'image/bmp',
    'heic' => 'image/heic',
    'svg' => 'image/svg+xml',
    'pdf' => 'application/pdf',
    'txt' || 'md' => 'text/plain',
    'csv' => 'text/csv',
    'doc' => 'application/msword',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls' => 'application/vnd.ms-excel',
    'xlsx' =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt' => 'application/vnd.ms-powerpoint',
    'pptx' =>
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'zip' => 'application/zip',
    'mp3' => 'audio/mpeg',
    'mp4' => 'video/mp4',
    'eml' => 'message/rfc822',
    _ => 'application/octet-stream',
  };
}
