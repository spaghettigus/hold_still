import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'layout_recorder.dart';

/// The jumps a project has today, one a line: how far, what, in which test.
class KnownJumps {
  KnownJumps(this.file);

  final File file;

  /// The [jumps] of [test] that are not listed, or went further than listed.
  List<LayoutFinding> newIn(String test, List<LayoutFinding> jumps) {
    if (jumps.isEmpty || !file.existsSync()) return jumps;
    final listed = _read(file.readAsStringSync());
    return [
      for (final jump in jumps)
        if (jump.edges.far > (listed[_key(test, jump)] ?? 0) + 1) jump,
    ];
  }

  /// Lists [jumps] as known in [test].
  ///
  /// It never takes one off, because two tests can share a name. Test files run
  /// side by side, so the file is locked while it changes.
  void add(String test, List<LayoutFinding> jumps) {
    if (jumps.isEmpty) return;
    file.parent.createSync(recursive: true);
    final open = file.openSync(mode: FileMode.append);
    try {
      open.lockSync(FileLock.blockingExclusive);
      open.setPositionSync(0);
      final listed = _read(utf8.decode(open.readSync(open.lengthSync())));
      for (final jump in jumps) {
        final key = _key(test, jump);
        final px = jump.edges.far.round();
        listed[key] = math.max(px, listed[key] ?? 0);
      }
      final keys = listed.keys.toList()..sort();
      open
        ..truncateSync(0)
        ..setPositionSync(0)
        ..writeStringSync(
          [for (final key in keys) '${listed[key]} px\t$key\n'].join(),
        );
    } finally {
      open.closeSync();
    }
  }

  static String _key(String test, LayoutFinding jump) =>
      '${_flat(jump.element)}\t${_flat(test)}';

  static String _flat(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  static Map<String, int> _read(String text) => {
    for (final line in const LineSplitter().convert(text))
      if (line.indexOf(' px\t') case final end when end > 0)
        line.substring(end + 4):
            num.tryParse(line.substring(0, end))?.round() ?? 0,
  };
}
