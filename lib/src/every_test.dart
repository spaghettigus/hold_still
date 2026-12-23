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
/// Only jumps of at least [atLeast] pixels count here. Shakes and the rest need
/// `expectHoldsStill`, and a tap inside one of those is left to it.
///
/// While something is animating, it draws the frames a long `pump` skips over.
/// A test that depends on them being skipped goes in [skip], by its own
/// description, without its group's.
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

  final _web = _WebLeftOn(HttpOverrides.current);
  HttpOverrides? _noWeb;

  LayoutRecorder? _recorder;

  /// Whether the tap has not been drawn yet.
  var _isNew = false;

  /// Whether something was animating before the tap.
  var _wasBusy = false;

  var _elapsed = Duration.zero;
  var _sinceLook = Duration.zero;
  var _watching = false;
  var _jumps = <LayoutFinding>[];

  bool get _isAnimating => transientCallbackCount > 0;

  @override
  void initInstances() {
    super.initInstances();
    // Flutter turns the web off for widget tests. This runs for every test
    // file, so it waits for the first widget test.
    _noWeb = HttpOverrides.current;
    HttpOverrides.global = _web;
  }

  /// Looks at the frame just drawn, if it is 16 ms after the last look. One drawn
  /// in between is left out, or an even slide would seem to go in fits and
  /// starts.
  void _drew(Duration time, {required bool between}) {
    if (_recorder == null) return;
    // What the tap itself did counts from its first frame, whenever that is.
    if (!_isNew || _wasBusy) _elapsed += time;
    _isNew = false;
    if (_elapsed > _longest) return _finish();
    _sinceLook += time;
    if (between && _sinceLook > Duration.zero && _sinceLook < _step) return;
    _sinceLook = Duration.zero;
    _recorder?.frame(_elapsed.inMilliseconds);
  }

  /// Judges the tap being watched, if there is one.
  void _finish() {
    final recorder = _recorder;
    _recorder = null;
    if (recorder == null) return;
    _jumps.addAll(
      recorder
          .end('', atLeast: atLeast, cutShort: _isAnimating)
          .where((f) => f.kind == LayoutFindingKind.jump),
    );
  }

  bool _skips(String test) =>
      skip.any((name) => test == name || test.startsWith('$name (variant: '));

  @override
  Future<void> runTest(
    Future<void> Function() testBody,
    VoidCallback invariantTester, {
    String description = '',
  }) => super.runTest(
    () async {
      _jumps = [];
      _recorder = null;
      _watching = !_skips(description);
      if (identical(HttpOverrides.current, _web)) {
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
      _elapsed = _sinceLook = Duration.zero;
      _isNew = true;
      _wasBusy = _isAnimating;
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
    // That tap is being checked closely, with its own list of what may move.
    if (LayoutRecorder.isWatchingClosely) _recorder = null;
    var left = duration ?? Duration.zero;
    // The frames in between are drawn only while something is animating. A new
    // animation starts in the frame it always did, so it ends up where it
    // always did.
    while (_recorder != null &&
        left > Duration.zero &&
        (_isNew ? _wasBusy : _isAnimating)) {
      final toNextLook = _step - _sinceLook;
      final step = left < toNextLook ? left : toNextLook;
      await super.pump(step, newPhase);
      left -= step;
      _drew(step, between: true);
      if (left == Duration.zero) return;
    }
    final between = _isAnimating && left == Duration.zero;
    await super.pump(duration == null ? null : left, newPhase);
    _drew(left, between: between);
  }
}

/// The web as it was. Its own class, so that a test that turns the web on for
/// itself can be told from one that did nothing.
class _WebLeftOn extends HttpOverrides {
  _WebLeftOn(this.before);

  final HttpOverrides? before;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      before?.createHttpClient(context) ?? super.createHttpClient(context);

  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) =>
      before?.findProxyFromEnvironment(url, environment) ??
      super.findProxyFromEnvironment(url, environment);
}
