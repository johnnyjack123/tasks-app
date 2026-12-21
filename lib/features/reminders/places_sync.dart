/// Saved places synced through the user's Nextcloud files: one JSON file per
/// place in `data/places` of the app's folder, readable there, kept in step
/// with ETags like the tasks in CalDAV.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../attachments/nextcloud_files.dart';
import '../sync/dav_client.dart';
import '../sync/nextcloud_account.dart';
import 'saved_places.dart';

/// The folder of the places in the user's files, in the app's [folder].
/// Other data that syncs this way gets a folder of its own beside it.
String placesFolderIn(String folder) => '$folder/data/places';

/// What [syncPlaces] needs of a folder of files.
abstract interface class PlaceFiles {
  /// The ETag of every file in the folder, by name; null if the folder is
  /// missing.
  Future<Map<String, String>?> list();

  Future<void> createFolder();

  /// The file's text and ETag; null if it is gone.
  Future<({String text, String? etag})?> read(String name);

  /// Writes [text] to [name]: only as a new file unless [etag] is given,
  /// then only over that version; over anything with [force]. Returns the
  /// new ETag if the server tells it.
  ///
  /// Throws [PreconditionFailed] when the file is not as assumed.
  Future<String?> write(
    String name,
    String text, {
    String? etag,
    bool force = false,
  });

  /// Renames [from] to [to], only if [from] still is version [etag].
  ///
  /// Throws [PreconditionFailed] when [from] changed or is gone, or [to] is
  /// taken.
  Future<void> move(String from, String to, {String? etag});

  /// Deletes [name], only if it still is version [etag].
  ///
  /// Throws [PreconditionFailed] when it changed.
  Future<void> delete(String name, {String? etag});
}

/// [PlaceFiles] in [account]'s Nextcloud, at [placesFolderIn] its app
/// folder, which it must have.
class NextcloudPlaceFiles implements PlaceFiles {
  NextcloudPlaceFiles(this.dav, this.account)
    : _path = placesFolderIn(account.folder!),
      _folder =
          '${nextcloudFileUrl(account, placesFolderIn(account.folder!)).path}/';

  final DavClient dav;
  final NextcloudAccount account;
  final String _path;
  final String _folder;

  String _href(String name) => '$_folder${Uri.encodeComponent(name)}';

  @override
  Future<Map<String, String>?> list() => dav.fileEtags(_folder);

  @override
  Future<void> createFolder() => makeNextcloudFolders(dav, account, _path);

  @override
  Future<({String text, String? etag})?> read(String name) async {
    final file = await dav.get(_href(name));
    return file == null ? null : (text: file.ics, etag: file.etag);
  }

  @override
  Future<String?> write(
    String name,
    String text, {
    String? etag,
    bool force = false,
  }) => dav.put(
    _href(name),
    text,
    etag: etag,
    force: force,
    contentType: 'application/json; charset=utf-8',
  );

  @override
  Future<void> move(String from, String to, {String? etag}) =>
      dav.move(_href(from), _href(to), etag: etag);

  @override
  Future<void> delete(String name, {String? etag}) =>
      dav.delete(_href(name), etag: etag);
}

/// Syncs the saved places of [account] held by [places], once it has its
/// app folder; problems with the files are reported rather than thrown,
/// since the tasks synced fine.
Future<void> syncSavedPlaces(
  NextcloudAccount account,
  SavedPlacesController places, {
  DavClient? dav,
}) async {
  if (account.folder == null) return;
  final client = dav ?? DavClient(account);
  try {
    final before = places.state;
    places.applySync(
      before,
      await syncPlaces(before, NextcloudPlaceFiles(client, account)),
    );
  } on DavException catch (error, stack) {
    // Offline or signed out: the tasks' sync says so.
    if (error.failure != SyncFailure.server) rethrow;
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack, library: 'places'),
    );
  } finally {
    // Only a connection of its own; one given goes on to the next step.
    if (dav == null) client.close();
  }
}

/// Brings [state] and the files in [files] in line, and returns the state
/// afterwards.
///
/// The files are the truth for what other devices did: a place whose file
/// is gone was removed elsewhere, a file this device does not know is a
/// place saved elsewhere. Of a place changed both here and elsewhere, the
/// later change wins ([SavedPlace.modified]); a change here also wins over
/// a removal elsewhere, which this device cannot date. A missing folder
/// means nothing was synced yet, or the user deleted it: then everything
/// here goes up again instead of being lost.
///
/// A file named like a place here that is not one ([PreconditionFailed])
/// leaves that place to the next sync, which reads the file first.
Future<PlacesState> syncPlaces(PlacesState state, PlaceFiles files) async {
  final places = {for (final place in state.places) place.id: place};
  final known = {...state.files};
  final changed = {...state.changed};
  final removed = {...state.removed};

  var listing = await files.list();
  if (listing == null) {
    await files.createFolder();
    listing = const {};
    known.clear();
    removed.clear();
    changed.addAll(places.keys);
  }

  // Each place's file now, read where it is new or changed.
  final byName = {
    for (final MapEntry(key: id, value: file) in known.entries) file.name: id,
  };
  final found = <String, List<_Found>>{};
  for (final MapEntry(key: name, value: etag) in listing.entries) {
    final id = byName[name];
    if (id != null &&
        known[id]!.etag == etag &&
        (places.containsKey(id) || removed.containsKey(id))) {
      found.putIfAbsent(id, () => []).add(_Found(null, known[id]!));
      continue;
    }
    final file = await files.read(name);
    final place = file == null ? null : _decode(file.text);
    // Not a place, e.g. something the user put there: left alone.
    if (place == null) continue;
    found
        .putIfAbsent(place.id, () => [])
        .add(
          _Found(place, PlaceFile(name, file!.etag ?? etag, place.modified)),
        );
  }

  // Two files of one place, from renames on two devices at once: the
  // later version stays.
  final remote = <String, _Found>{};
  for (final MapEntry(key: id, value: copies) in found.entries) {
    copies.sort(
      (a, b) => _time(b.file.modified).compareTo(_time(a.file.modified)),
    );
    remote[id] = copies.first;
    for (final stale in copies.skip(1)) {
      await _quietly(
        () => files.delete(stale.file.name, etag: stale.file.etag),
      );
    }
  }

  // Places only in the files: removed here, or saved elsewhere.
  for (final MapEntry(key: id, value: copy) in remote.entries) {
    if (places.containsKey(id)) continue;
    final gone = removed.remove(id);
    if (gone != null) {
      if (copy.place == null || copy.file.etag == gone.etag) {
        await _quietly(
          () => files.delete(copy.file.name, etag: copy.file.etag),
        );
        continue;
      }
      // Changed elsewhere after this device last saw it: that counts.
    }
    final place = copy.place;
    if (place == null) continue;
    known[id] = copy.file;
    // Saved under the same name here before it ever synced, e.g. "Home" on
    // two devices from before places synced: the same place, under the id
    // the files already have.
    final twin = places.values
        .where((p) => p.name == place.name && !known.containsKey(p.id))
        .firstOrNull;
    if (twin != null) {
      places.remove(twin.id);
      changed.remove(twin.id);
      if (_time(twin.modified).isAfter(_time(place.modified))) {
        places[id] = twin.copyWith(id: id);
        changed.add(id);
        continue;
      }
    }
    places[id] = place;
  }

  // Places here: take what changed elsewhere, send what changed here.
  for (final place in [...places.values]) {
    final id = place.id;
    final copy = remote[id];
    final file = known[id];
    if (!changed.contains(id)) {
      if (copy == null && file != null) {
        places.remove(id);
        known.remove(id);
      } else if (copy?.place case final newer?) {
        places[id] = newer;
        known[id] = copy!.file;
      }
      if (copy != null || file != null) continue;
    }
    var base = copy?.file;
    // Read because it is not the file last seen: changed or renamed there.
    if (copy?.place case final other? when copy!.file != file) {
      if (!_time(other.modified).isBefore(_time(place.modified))) {
        places[id] = other;
        known[id] = copy.file;
        changed.remove(id);
        continue;
      }
      base = copy.file;
    }
    final name = placeFileName(place);
    final text = _encode(place);
    try {
      final String? etag;
      if (base == null) {
        etag = await files.write(name, text);
      } else if (base.name == name) {
        etag = await files.write(name, text, etag: base.etag);
      } else {
        await files.move(base.name, name, etag: base.etag);
        etag = await files.write(name, text, force: true);
      }
      known[id] = PlaceFile(name, etag, place.modified);
      changed.remove(id);
    } on PreconditionFailed {
      // Changed or taken meanwhile; the next sync reads it first.
    }
  }

  // Removed here and gone there too.
  removed.removeWhere((id, _) => !remote.containsKey(id));

  return PlacesState(
    places: [
      for (final place in state.places) ?places[place.id],
      for (final place in places.values)
        if (state.placeById(place.id) == null) place,
    ],
    files: known,
    changed: changed,
    removed: removed,
  );
}

/// The file a place is kept in: its name, as far as file names allow.
@visibleForTesting
String placeFileName(SavedPlace place) {
  final clean = place.name
      .replaceAll(RegExp(r'[\\/:*?"<>|#%\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final short = clean.length > 60 ? clean.substring(0, 60).trim() : clean;
  // Names of dots alone are no file names.
  return short.replaceAll('.', '').isEmpty ? '${place.id}.json' : '$short.json';
}

class _Found {
  const _Found(this.place, this.file);

  /// Null for a file unchanged since this device last saw it.
  final SavedPlace? place;
  final PlaceFile file;
}

DateTime _time(DateTime? modified) =>
    modified ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

/// Deletes stay quiet when the file changed or is gone meanwhile: the next
/// sync sees what is there.
Future<void> _quietly(Future<void> Function() delete) async {
  try {
    await delete();
  } on PreconditionFailed {
    // See above.
  }
}

/// A place as its file holds it: readable, so users can look it up.
String _encode(SavedPlace place) => const JsonEncoder.withIndent('  ').convert({
  'id': place.id,
  'name': place.name,
  'latitude': place.latitude,
  'longitude': place.longitude,
  if (place.address.isNotEmpty) 'address': place.address,
  if (place.modified case final at?) 'modified': at.toUtc().toIso8601String(),
});

SavedPlace? _decode(String text) {
  try {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?>) return null;
    final id = json['id'], name = json['name'];
    final latitude = json['latitude'], longitude = json['longitude'];
    if (id is! String || id.isEmpty || name is! String) return null;
    if (latitude is! num || longitude is! num) return null;
    final modified = json['modified'];
    return SavedPlace(
      id: id,
      name: name,
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
      address: json['address'] as String? ?? '',
      modified: modified is String
          ? DateTime.tryParse(modified)?.toUtc()
          : null,
    );
  } on FormatException {
    return null;
  }
}
