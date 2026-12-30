/// Limits every request to the user's server keeps, whatever it answers.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// The most a CalDAV answer may hold. A REPORT of a large calendar is a
/// few MB (about 1 KB a task); a server that sends more is broken or
/// hostile, and the text would otherwise be held in memory in full.
const maxDavResponse = 64 * 1024 * 1024;

/// The most a login answer may hold: a few hundred bytes of JSON.
const maxLoginResponse = 1024 * 1024;

/// The most an attachment download may hold when its size is not known.
const maxDownload = 1024 * 1024 * 1024;

/// The most an attachment download may hold whatever size its task names:
/// beyond any file one attaches to a task. The size is data, which anyone
/// who may edit a shared list can write.
const maxNamedDownload = 16 * maxDownload;

/// How much a download of an attachment of [size] bytes, as its task
/// names it, may hold: at least [maxDownload], since the file may have
/// grown in Nextcloud since, and at most [maxNamedDownload].
int downloadLimit(int? size) =>
    (size ?? 0).clamp(maxDownload, maxNamedDownload);

/// An answer longer than a limit of this file.
class TooLarge implements Exception {
  const TooLarge(this.limit);

  final int limit;

  @override
  String toString() => 'answer longer than $limit bytes';
}

/// Reads [response] whole, throwing [TooLarge] beyond [limit] bytes: at
/// once when its Content-Length says so, else once that much arrived.
Future<Uint8List> readLimited(HttpClientResponse response, int limit) async {
  if (response.contentLength > limit) throw TooLarge(limit);
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response) {
    bytes.add(chunk);
    if (bytes.length > limit) throw TooLarge(limit);
  }
  return bytes.takeBytes();
}

/// [response] passed on, throwing [TooLarge] beyond [limit] bytes.
Stream<List<int>> limited(HttpClientResponse response, int limit) async* {
  if (response.contentLength > limit) throw TooLarge(limit);
  var read = 0;
  await for (final chunk in response) {
    read += chunk.length;
    if (read > limit) throw TooLarge(limit);
    yield chunk;
  }
}

/// Whether a redirect from [from] to [to] may carry the user's
/// credentials: to the same server only, which is the same host and port,
/// and never from TLS to plain text. http to https on their default ports
/// is the one change allowed, as servers redirect to their TLS address.
bool keepsCredentials(Uri from, Uri to) {
  if (to.host.toLowerCase() != from.host.toLowerCase()) return false;
  if (to.isScheme(from.scheme)) return to.port == from.port;
  return from.isScheme('http') &&
      to.isScheme('https') &&
      from.port == 80 &&
      to.port == 443;
}
