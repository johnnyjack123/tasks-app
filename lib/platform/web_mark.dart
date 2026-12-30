/// Windows' mark on a file from the internet (its `Zone.Identifier`
/// stream, "Mark of the Web"), as browsers give every download: opening a
/// marked program or script, Windows asks first; Office opens a marked
/// document in Protected View, macros off. fsguard knows no alternate data
/// streams, so the file is checked through the guard and its stream then
/// read or written directly.
library;

import 'dart:io';

import 'package:fsguard/fsguard.dart';

const _internetZone = '[ZoneTransfer]\r\nZoneId=3\r\n';

/// Marks [path], which [guard] may write, as from the internet.
void markFromInternet(Guard guard, String path) {
  if (!Platform.isWindows) return;
  guard.check('write', path);
  try {
    // fsguard: allow(the Zone.Identifier stream of a file just checked)
    File('$path:Zone.Identifier').writeAsStringSync(_internetZone, flush: true);
  } on FileSystemException {
    // FAT and exFAT drives have no streams; nothing to mark there.
  }
}

/// Gives [to] the mark of [from], if it has one: fsguard copies a file's
/// bytes and not its streams, where Windows' own copy keeps the mark, so a
/// file from the internet would lose it on the way.
///
/// [to] must be the file [guard] has just written as a copy of [from]; its
/// stream belongs to it, though a guard that may only create files in its
/// folder could not be asked to write it again.
void carryWebMark(Guard guard, String from, String to) {
  if (!Platform.isWindows) return;
  guard.check('read', from);
  final String mark;
  try {
    // fsguard: allow(the Zone.Identifier stream of a file just checked)
    mark = File('$from:Zone.Identifier').readAsStringSync();
  } on FileSystemException {
    // Not marked, or on a drive without streams.
    return;
  }
  try {
    // fsguard: allow(the stream of the copy the guard just wrote)
    File('$to:Zone.Identifier').writeAsStringSync(mark, flush: true);
  } on FileSystemException {
    // A drive without streams, such as a USB stick: nothing to keep.
  }
}
