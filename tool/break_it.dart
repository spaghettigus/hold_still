/// Takes the rules out of hold_still one at a time and checks that its tests
/// notice.
///
///     dart run tool/break_it.dart
///
/// Each broken copy lives in its own temporary folder. This one is never
/// changed.
library;

import 'dart:io';

const _recorder = 'lib/src/layout_recorder.dart';
const _everyTest = 'lib/src/every_test.dart';
const _known = 'lib/src/known_jumps.dart';

/// What is taken out, where, and the line it is taken out of.
const _breaks = [
  (
    'One frame is too fast',
    _recorder,
    'if (step > 3.0 * neighborMax) {',
    'if (false) {',
  ),
  (
    'Coming back counts',
    _recorder,
    'if (netDelta <= thresholdDp) {',
    'if (false) {',
  ),
  (
    'A swap has to land in the same place',
    _recorder,
    'if (delta > thresholdDp) {',
    'if (false) {',
  ),
  (
    'Gone for a frame counts',
    _recorder,
    'if (hiddenStartIdx != null) {',
    'if (false) {',
  ),
  (
    'What nobody can see is not judged',
    _recorder,
    'opacity >= minVisibleOpacity &&',
    '',
  ),
  (
    'Turning on the spot is not moving',
    _recorder,
    'if (m[1].abs() > 0.001 || m[4].abs() > 0.001) {',
    'if (false) {',
  ),
  (
    'A shake is not a jump',
    _recorder,
    'found.removeWhere((f) => f.kind == LayoutFindingKind.jump);',
    '',
  ),
  (
    'Sliding off screen is not a jump',
    _recorder,
    'unseenPathFramesAfter(\n              phaseStartIndex + phaseMovingFrames + 1,\n              phaseLongestStep,\n            );',
    '0;',
  ),
  (
    'Growing is not moving',
    _recorder,
    'finding.edges.shift.distance <= thresholdDp',
    'false',
  ),
  (
    'A dragged list may carry its rows',
    _recorder,
    'if (_scrolled.contains(entry.key)) continue;',
    '',
  ),
  (
    'Two things with one name are not a swap',
    _recorder,
    "if (counts[base] != 1 || !base.endsWith('\"')) return const [];",
    '',
  ),
  (
    'A button and its words are one thing',
    _recorder,
    'if (!_isInside(elementOf(f), elements)) f,',
    'f,',
  ),
  (
    'Words are named before icons',
    _recorder,
    "whole.where((f) => f.element.contains('\"'))",
    'whole',
  ),
  (
    'What is ignored stays out',
    _recorder,
    'if (skipped.contains(e)) return;',
    '',
  ),
  (
    'Frames a test skips are drawn',
    _everyTest,
    'final step = left < toNextLook ? left : toNextLook;',
    'final step = left;',
  ),
  (
    'Frames are looked at evenly',
    _everyTest,
    'if (!_unseen) _recorder',
    '_recorder',
  ),
  (
    'A new page ends the look',
    _everyTest,
    '_finish(); // The test is showing something else now.',
    '',
  ),
  (
    'Only widget tests lose the web',
    _everyTest,
    'HttpOverrides.global = _webBefore;',
    '',
  ),
  (
    'Small moves are let go',
    _everyTest,
    'f.edges.shift.distance >= atLeast',
    'true',
  ),
  (
    'A listed jump may not grow',
    _known,
    '(listed[_key(test, jump)] ?? 0) + 1)',
    '(listed[_key(test, jump)] ?? 0) + 9999)',
  ),
  (
    'The list keeps what it had',
    _known,
    '_read(utf8.decode(open.readSync(open.lengthSync())))',
    '<String, int>{}',
  ),
];

Future<void> main() async {
  final here = Directory.current;
  final flutter = Platform.environment['FLUTTER'] ?? 'flutter';
  final results = List<String?>.filled(_breaks.length, null);
  var next = 0;

  Future<void> worker() async {
    while (next < _breaks.length) {
      final i = next++;
      final (_, path, from, to) = _breaks[i];
      final copy = Directory.systemTemp.createTempSync('hold_still_broken_');
      try {
        for (final part in ['lib', 'test', 'pubspec.yaml', '.dart_tool']) {
          await Process.run('cp', ['-R', '${here.path}/$part', copy.path]);
        }
        // The package's own code has to come from the copy.
        final config = File('${copy.path}/.dart_tool/package_config.json');
        config.writeAsStringSync(
          config.readAsStringSync().replaceAll(
            here.uri.toString().replaceFirst(RegExp(r'/$'), ''),
            copy.uri.toString().replaceFirst(RegExp(r'/$'), ''),
          ),
        );
        final file = File('${copy.path}/$path');
        final code = file.readAsStringSync();
        if (from.allMatches(code).length != 1) {
          results[i] = 'the line to break was not found once';
          continue;
        }
        file.writeAsStringSync(code.replaceFirst(from, to));
        final run = await Process.run(flutter, [
          'test',
          '--no-pub',
          // On GitHub it would print its results another way.
          '--reporter=compact',
        ], workingDirectory: copy.path);
        final out = '${run.stdout}';
        final failed = RegExp(r' -(\d+): Some tests failed').firstMatch(out);
        results[i] = failed != null
            ? null
            : out.contains('All tests passed')
            ? 'no test noticed'
            : 'the tests did not run';
        stdout.writeln(
          (results[i] ?? '${failed![1]} failed').padRight(24) + _breaks[i].$1,
        );
      } finally {
        copy.deleteSync(recursive: true);
      }
    }
  }

  await Future.wait([for (var w = 0; w < 3; w++) worker()]);
  final missed = [
    for (final (i, r) in results.indexed)
      if (r != null) '${_breaks[i].$1}: $r',
  ];
  stdout.writeln(
    '\n${_breaks.length - missed.length} of ${_breaks.length} caught.',
  );
  if (missed.isNotEmpty) {
    stdout.writeln(missed.join('\n'));
    exitCode = 1;
  }
}
