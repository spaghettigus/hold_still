import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'known_jumps.dart';
import 'layout_recorder.dart';

/// Checks every tap in the widget tests you already have, and fails a test in
/// which something jumps.
///
/// Call it from `test/flutter_test_config.dart`:
///
/// ```dart
/// Future<void> testExecutable(FutureOr<void> Function() testMain) =>
///     holdStillInEveryTest(testMain);
/// ```
///
/// Run `HOLD_STILL=update flutter test` once to list the jumps you have today
/// in [knownJumps]. From then on only a new one fails, or an old one that got
/// bigger. After you fix some, delete the file and list them again.
///
/// Only things that end up at least [atLeast] pixels away, and get there in one
/// frame, count here. Shakes and the rest need `expectHoldsStill`.
///
/// It draws the frames a long `pump` skips over. A test that depends on them
/// being skipped goes in [skip], by its description.
Future<void> holdStillInEveryTest(
  FutureOr<void> Function() testMain, {
  double atLeast = 4,
  String knownJumps = 'test/known_jumps.txt',
  Set<String> skip = const {},
  @visibleForTesting
  void Function(String test, List<LayoutFinding> jumps)? report,
}) async {
  _HoldStillBinding(
    atLeast: atLeast,
    known: KnownJumps(File(knownJumps)),
    skip: skip,
    update: Platform.environment['HOLD_STILL'] == 'update',
    report: report,
  );
  await testMain();
}

class _HoldStillBinding extends AutomatedTestWidgetsFlutterBinding {
  _HoldStillBinding({
    required this.atLeast,
    required this.known,
    required this.skip,
    required this.update,
    this.report,
  });

  final double atLeast;
  final KnownJumps known;
  final Set<String> skip;
  final bool update;
  final void Function(String test, List<LayoutFinding> jumps)? report;

  static const _step = Duration(milliseconds: 16);
  static const _longest = Duration(seconds: 2);

  final HttpOverrides? _webBefore = HttpOverrides.current;
  HttpOverrides? _noWeb;

  LayoutRecorder? _recorder;
  var _elapsed = Duration.zero;
  var _unseen = false;
  var _watching = false;
  var _jumps = <LayoutFinding>[];

  @override
  void initInstances() {
    super.initInstances();
    // Flutter turns the web off for widget tests. This runs for every test
    // file, so it waits for the first widget test.
    _noWeb = HttpOverrides.current;
    HttpOverrides.global = _webBefore;
  }

  /// Looks at the frame just drawn, 16 ms after the last look. A frame drawn in
  /// between is left out, or an even slide would seem to go in fits and starts.
  void _look() {
    _unseen = _elapsed.inMicroseconds % _step.inMicroseconds != 0;
    if (!_unseen) _recorder?.frame(_elapsed.inMilliseconds);
  }

  /// Judges the tap being watched, if there is one.
  void _finish() {
    final recorder = _recorder;
    _recorder = null;
    if (recorder == null) return;
    if (_unseen) recorder.frame(_elapsed.inMilliseconds);
    _jumps.addAll(
      recorder
          .end('')
          .where(
            (f) =>
                f.kind == LayoutFindingKind.jump &&
                f.edges.shift.distance >= atLeast,
          ),
    );
  }

  @override
  Future<void> runTest(
    Future<void> Function() testBody,
    VoidCallback invariantTester, {
    String description = '',
  }) => super.runTest(
    () async {
      _jumps = [];
      _recorder = null;
      _watching = !skip.contains(description);
      if (identical(HttpOverrides.current, _webBefore)) {
        HttpOverrides.global = _noWeb;
      }
      try {
        await testBody();
        _finish();
      } finally {
        _watching = false;
        _recorder = null;
      }
      if (update) return known.add(description, _jumps);
      final fresh = known.newIn(description, _jumps);
      if (report != null) return report!(description, fresh);
      if (fresh.isNotEmpty) fail(describeFindings(fresh));
    },
    invariantTester,
    description: description,
  );

  @override
  void dispatchEvent(PointerEvent event, HitTestResult? hitTestResult) {
    if (_watching && event is PointerDownEvent) {
      _finish();
      _elapsed = Duration.zero;
      _unseen = false;
      _recorder = LayoutRecorder.everything()..begin();
    } else if (event is PointerMoveEvent) {
      _recorder = null; // A drag is meant to move things.
    }
    super.dispatchEvent(event, hitTestResult);
  }

  @override
  void attachRootWidget(Widget rootWidget) {
    _finish(); // The test is showing something else now.
    super.attachRootWidget(rootWidget);
  }

  @override
  Future<void> pump([
    Duration? duration,
    EnginePhase newPhase = EnginePhase.sendSemanticsUpdate,
  ]) async {
    var left = duration ?? Duration.zero;
    if (_recorder == null || left == Duration.zero) {
      await super.pump(duration, newPhase);
      return _look();
    }
    while (left > Duration.zero && _recorder != null && _elapsed < _longest) {
      final toNextLook = _step - _elapsed % _step;
      final step = left < toNextLook ? left : toNextLook;
      await super.pump(step, newPhase);
      left -= step;
      _elapsed += step;
      _look();
    }
    if (left > Duration.zero) {
      _finish();
      await super.pump(left, newPhase);
    }
  }
}

extension on Duration {
  Duration operator %(Duration other) =>
      Duration(microseconds: inMicroseconds % other.inMicroseconds);
}
