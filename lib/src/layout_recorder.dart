// Frame-by-frame layout stability recorder for widget tests.
//
// Around a single user action, [LayoutRecorder.record] pumps 16 ms frames until
// the screen is still (bounded) and samples every mounted match of each watched
// finder separately by identity, computing global rect, clipped visible rect,
// and effective opacity.
//
// Rules:
// - Motion findings (`jump`, `wobble`, `secondMove`, `late`) are judged within
//   one identity only, ignoring frames where its own opacity is under 0.05 or
//   where it is fully clipped away.
// - A hand-over (one identity leaves, another comes) is allowed when the two
//   fade across each other or when the new one stands within 1 dp of the old.
//   It is a `handOff` finding when the change is a hard cut AND any edge
//   differs by more than 1 dp, and a `flash` when a frame shows neither.
//   Remount alone, with nothing visibly changed, is not a finding.
// - Every motion/hand-off finding reports which edges moved (left, top, right,
//   bottom) and by how much.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The six layout-stability defects [LayoutRecorder] detects.
enum LayoutFindingKind {
  /// Moved or resized > 1 dp without an animated path: in one frame, or in too
  /// few to follow.
  jump,

  /// Ended where it began (<= 1 dp) but strayed > 1 dp along the way.
  wobble,

  /// Came to rest after moving, then moved again for the same action.
  secondMove,

  /// First moved later than [LayoutRecorder.lateThresholdMs] allows. Only
  /// looked for when that is set.
  late,

  /// Hard cut from one identity to another whose edges differ by > 1 dp.
  handOff,

  /// No visible match for >= 1 frame between two visible frames.
  flash,
}

/// Signed edge deltas (`b - a`) in logical pixels.
@immutable
class EdgeDeltas {
  const EdgeDeltas({
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
  });

  factory EdgeDeltas.between(Rect a, Rect b) => EdgeDeltas(
    left: b.left - a.left,
    top: b.top - a.top,
    right: b.right - a.right,
    bottom: b.bottom - a.bottom,
  );

  static const EdgeDeltas zero = EdgeDeltas();

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get maxAbs => math.max(
    math.max(left.abs(), top.abs()),
    math.max(right.abs(), bottom.abs()),
  );

  /// How far the whole thing changed place, across or down, whichever is more.
  double get far => math.max(shift.dx.abs(), shift.dy.abs());

  /// Where the whole thing went. Zero when it only grew or shrank
  /// from an edge that stayed, or around its middle.
  Offset get shift => Offset(_both(left, right), _both(top, bottom));

  static double _both(double a, double b) =>
      a.sign != b.sign ? 0 : a.sign * math.min(a.abs(), b.abs());

  /// Signed summary of every edge that moved by at least [minDp].
  String describe({double minDp = 0.5}) {
    final parts = <String>[
      if (left.abs() >= minDp) 'left:${_signed(left)}dp',
      if (top.abs() >= minDp) 'top:${_signed(top)}dp',
      if (right.abs() >= minDp) 'right:${_signed(right)}dp',
      if (bottom.abs() >= minDp) 'bottom:${_signed(bottom)}dp',
    ];
    return parts.join(', ');
  }

  static String _signed(double v) =>
      '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}';

  @override
  String toString() => describe();
}

/// One sampled frame for one matched identity of a watched finder.
class ElementFrameSample {
  const ElementFrameSample({
    required this.timeMs,
    required this.visible,
    required this.opacity,
    required this.rect,
    required this.clippedRect,
    required this.element,
    required this.state,
  });

  final int timeMs;
  final bool visible;
  final double opacity;
  final Rect? rect;
  final Rect? clippedRect;
  final Element element;
  final State? state;

  /// Identity token: prefers [State] when stateful, else [Element].
  Object get identity => state ?? element;
}

class _FrameSnapshot {
  const _FrameSnapshot(this.timeMs, this.matches);

  final int timeMs;
  final List<ElementFrameSample> matches;
}

/// One detected layout-stability finding.
@immutable
class LayoutFinding {
  const LayoutFinding({
    required this.action,
    required this.element,
    required this.kind,
    required this.distanceDp,
    required this.durationMs,
    required this.atMs,
    this.edges = EdgeDeltas.zero,
    this.detail = '',
    this.alsoMoved = 0,
    this.path = '',
  });

  final String action;
  final String element;
  final LayoutFindingKind kind;

  /// Peak movement/resize in logical pixels (0 for flash).
  final double distanceDp;

  /// Duration in milliseconds (e.g. flash length, wobble span, move span).
  final int durationMs;

  /// First frame timestamp (ms after action) where the defect occurred.
  final int atMs;

  /// Signed movement of each edge (`left`, `top`, `right`, `bottom`).
  final EdgeDeltas edges;

  /// How the finding was reached, for debugging.
  final String detail;

  /// How many other things moved the same way in the same frame.
  final int alsoMoved;

  /// Where it stood, frame by frame, drawn in one line. A jump is a cliff and a
  /// glide is a slope.
  final String path;

  LayoutFinding _with({int? alsoMoved, String? path}) => LayoutFinding(
    action: action,
    element: element,
    kind: kind,
    distanceDp: distanceDp,
    durationMs: durationMs,
    atMs: atMs,
    edges: edges,
    detail: detail,
    alsoMoved: alsoMoved ?? this.alsoMoved,
    path: path ?? this.path,
  );

  @override
  String toString() {
    String px(double by) => '${by.toStringAsFixed(by < 10 ? 1 : 0)} px';
    final Offset(:dx, :dy) = edges.shift;
    final ways = [
      if (dx.abs() * 3 >= dy.abs() && dx != 0)
        (dx.abs(), '${px(dx.abs())} ${dx > 0 ? 'right' : 'left'}'),
      if (dy.abs() * 3 >= dx.abs() && dy != 0)
        (dy.abs(), '${px(dy.abs())} ${dy > 0 ? 'down' : 'up'}'),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final by = ways.isEmpty
        ? px(distanceDp)
        : ways.map((w) => w.$2).join(' and ');
    final frames = switch (durationMs ~/ 16) {
      <= 1 => 'one frame',
      2 => 'two frames',
      _ => 'three frames',
    };
    final what = switch (kind) {
      LayoutFindingKind.jump when ways.isEmpty =>
        'changed size by $by in $frames',
      LayoutFindingKind.jump => 'jumped $by in $frames',
      LayoutFindingKind.wobble => 'moved $by and came back',
      LayoutFindingKind.secondMove => 'stopped, then moved again ($by)',
      LayoutFindingKind.late => 'sat still, then moved $by',
      LayoutFindingKind.handOff =>
        'was swapped for a copy ${px(distanceDp)} away',
      LayoutFindingKind.flash => 'vanished for $durationMs ms',
    };
    return [
      if (action.isNotEmpty) '$action: ',
      '$element $what',
      if (atMs > 0) ', after $atMs ms',
      if (alsoMoved > 0) '. $alsoMoved more moved with it',
    ].join();
  }
}

/// Multi-frame smooth motion observed during a recording (used by
/// reduced-motion tests to assert that nothing glides).
@immutable
class LayoutGlide {
  const LayoutGlide({
    required this.action,
    required this.element,
    required this.distanceDp,
    required this.movingFrames,
    required this.atMs,
    required this.edges,
  });

  final String action;
  final String element;
  final double distanceDp;
  final int movingFrames;
  final int atMs;
  final EdgeDeltas edges;

  @override
  String toString() =>
      'LayoutGlide($action | $element | ${distanceDp.toStringAsFixed(1)}dp '
      'over $movingFrames frames @${atMs}ms [${edges.describe()}])';
}

/// Records watched elements at 16 ms intervals across user actions.
class LayoutRecorder {
  LayoutRecorder(
    this.watched, {
    this.frameStep = const Duration(milliseconds: 16),
    this.minListenDuration = const Duration(milliseconds: 400),
    this.quietWindow = const Duration(milliseconds: 256),
    this.defaultMaxDuration = const Duration(milliseconds: 2000),
    this.thresholdDp = 1.0,
    this.shortPhaseDp = 2.0,
    this.shortPhaseFrames = 4,
    this.lateThresholdMs,
    this.minVisibleOpacity = 0.05,
  }) : _everything = false,
       ignore = const [];

  /// Watches every text and every tappable thing that is on screen when an
  /// action starts, so nothing has to be named first. What [ignore] matches,
  /// and everything inside it, is left out.
  LayoutRecorder.everything({
    this.ignore = const [],
    this.frameStep = const Duration(milliseconds: 16),
    this.minListenDuration = const Duration(milliseconds: 400),
    this.quietWindow = const Duration(milliseconds: 256),
    this.defaultMaxDuration = const Duration(milliseconds: 2000),
    this.thresholdDp = 1.0,
    this.shortPhaseDp = 2.0,
    this.shortPhaseFrames = 4,
    this.lateThresholdMs,
    this.minVisibleOpacity = 0.05,
  }) : _everything = true,
       watched = {};

  final bool _everything;

  /// What [LayoutRecorder.everything] leaves out.
  final List<Finder> ignore;

  /// Map of human-readable element name -> Finder.
  final Map<String, Finder> watched;

  final Duration frameStep;
  final Duration minListenDuration;
  final Duration quietWindow;
  final Duration defaultMaxDuration;
  final double thresholdDp;

  /// A phase of motion that moves more than this many dp in fewer than
  /// [shortPhaseFrames] frames is a `jump`, whatever its shape: two frames of
  /// +50 and +20 are one jump, not a path. The frames of a path that began
  /// before the element could be seen (it fades in as it moves) count too, where
  /// each step is at least a third of the longest one seen: a faint drift is not
  /// the start of the snap after it. The distance is only what was seen.
  final double shortPhaseDp;
  final int shortPhaseFrames;

  /// When set, a first move later than this after the action is a `late`
  /// finding. Off by default: many good animations start late on purpose.
  final int? lateThresholdMs;
  final double minVisibleOpacity;

  final List<LayoutFinding> _allFindings = <LayoutFinding>[];
  final Set<String> _found = <String>{};

  /// The watched names no recording ever found mounted. Watching something that
  /// is never there proves nothing, so a test should expect this to be empty.
  List<String> get neverFound => [
    for (final name in watched.keys)
      if (!_found.contains(name)) name,
  ];
  final List<LayoutGlide> _allGlides = <LayoutGlide>[];

  /// All findings accumulated across all [record] calls.
  List<LayoutFinding> get findings =>
      List<LayoutFinding>.unmodifiable(_allFindings);

  /// All multi-frame smooth motions observed across all [record] calls.
  List<LayoutGlide> get glides => List<LayoutGlide>.unmodifiable(_allGlides);

  /// Runs [action], pumps 16 ms frames until still (bounded by [maxDuration]),
  /// analyses all watched elements, appends findings to [findings], and returns
  /// the findings for this action.
  ///
  /// [tester] is the `WidgetTester` of a widget test, or a
  /// `LiveWidgetController` to watch a running debug app.
  Future<List<LayoutFinding>> record(
    WidgetController tester,
    String actionName,
    Future<void> Function() action, {
    Duration? maxDuration,
    Duration? minListen,
  }) async {
    final maxMs = (maxDuration ?? defaultMaxDuration).inMilliseconds;
    final minMs = (minListen ?? minListenDuration).inMilliseconds;
    final stepMs = frameStep.inMilliseconds;
    final quietMs = quietWindow.inMilliseconds;

    begin();
    _watchedClosely++;
    var settled = false;
    try {
      await action();

      // Immediate post-action frame (t = 0) captures synchronous layout changes,
      // immediate cuts, and starts animations triggered by the action.
      await tester.pump();
      _failOnException(tester, actionName);
      frame(0);

      var quietForMs = 0;
      for (var elapsed = stepMs; elapsed <= maxMs; elapsed += stepMs) {
        await tester.pump(frameStep);
        _failOnException(tester, actionName);
        final changed = frame(elapsed);
        if (changed) {
          quietForMs = 0;
        } else {
          quietForMs += stepMs;
        }

        // Still for the quiet window, listened long enough (past an
        // entrance) and nothing is waiting to draw: only then is it over.
        if (elapsed >= minMs &&
            quietForMs >= quietMs &&
            !SchedulerBinding.instance.hasScheduledFrame) {
          settled = true;
          break;
        }
      }
    } finally {
      _watchedClosely--;
    }

    return end(actionName, cutShort: !settled);
  }

  /// Whether a [record] is under way. What checks every tap leaves those to it.
  static bool get isWatchingClosely => _watchedClosely > 0;
  static int _watchedClosely = 0;

  bool _cutShort = false;

  Map<String, List<_FrameSnapshot>> _samples = const {};
  final _scrolledFrom = <ScrollPosition, double>{};
  final _scrolled = <String>{};

  /// Starts a recording by hand: call it right before the action, then [frame]
  /// after every frame, then [end]. [record] does all three.
  void begin() {
    if (_everything) {
      watched
        ..clear()
        ..addAll(_onScreen());
    }
    _samples = {for (final name in watched.keys) name: <_FrameSnapshot>[]};
    _scrolledFrom.clear();
    _scrolled.clear();
    _captureFrame(_samples, 0);
  }

  /// Samples the frame just drawn, [ms] after the action. Returns whether
  /// anything changed since the last one.
  bool frame(int ms) => _captureFrame(_samples, ms);

  /// Judges what was recorded since [begin], and leaves out what changed place
  /// by less than [atLeast].
  ///
  /// With [cutShort] something was still moving when the recording stopped. The
  /// start of a glide looks like a jump, so what moved in the last frame is let
  /// go.
  List<LayoutFinding> end(
    String actionName, {
    double atLeast = 0,
    bool cutShort = false,
  }) {
    _cutShort = cutShort;
    final actionFindings = <LayoutFinding>[];
    for (final entry in _samples.entries) {
      if (_scrolled.contains(entry.key)) continue;
      for (final finding in _analyze(actionName, entry.key, entry.value)) {
        if (_everything &&
            finding.kind != LayoutFindingKind.flash &&
            (finding.edges.far <= thresholdDp || finding.edges.far < atLeast)) {
          continue;
        }
        actionFindings.add(
          finding._with(path: _pathOf(entry.value, finding.edges)),
        );
      }
    }
    if (_everything) _foldTogether(actionFindings);
    _allFindings.addAll(actionFindings);
    _samples = const {};
    return actionFindings;
  }

  static String _pathOf(List<_FrameSnapshot> frames, EdgeDeltas edges) {
    final shift = edges.shift;
    final across = shift.dx.abs() > shift.dy.abs();
    final stood = <double?>[
      for (final frame in frames)
        switch (frame.matches.where((m) => m.visible).firstOrNull?.rect) {
          null => null,
          final rect when across => rect.center.dx,
          final rect => -rect.center.dy,
        },
    ];
    final seen = stood.nonNulls.toList();
    if (seen.isEmpty) return '';
    var last = stood.length - 1;
    while (last > 0 && stood[last] == stood[last - 1]) {
      last--;
    }
    final shown = stood.take(math.max(12, last + 4)).toList();
    final low = seen.reduce(math.min);
    final span = math.max(seen.reduce(math.max) - low, 0.001);
    final columns = math.min(shown.length, 32);
    return [
      for (var c = 0; c < columns; c++)
        switch (shown[c * shown.length ~/ columns]) {
          null => ' ',
          final at => '▁▂▃▄▅▆▇█'[((at - low) / span * 7).round()],
        },
    ].join();
  }

  /// A list that scrolled is meant to carry its rows along, so what is in one
  /// is not judged. That goes for a list the action opened, too.
  void _noteScroll(String name, Element element) {
    var list = element.findAncestorStateOfType<ScrollableState>();
    while (list != null) {
      final position = list.position;
      if (position.hasPixels) {
        final from = _scrolledFrom[position] ??= position.pixels;
        if (position.pixels != from) _scrolled.add(name);
      }
      list = list.context.findAncestorStateOfType<ScrollableState>();
    }
  }

  /// Every text, text field and tappable thing mounted now, with a name a
  /// person would use. Two things can share a name.
  List<(String, Element)> _scan() {
    final skipped = {for (final f in ignore) ...f.evaluate()};
    final out = <(String, Element)>[];
    void visit(Element e) {
      if (skipped.contains(e)) return;
      final kind = switch (e.widget) {
        RichText() => 'text',
        EditableText() || TextSelectionGestureDetector() => 'text field',
        RawGestureDetector(:final gestures)
            when gestures.containsKey(TapGestureRecognizer) =>
          'button',
        _ => null,
      };
      if (kind != null) {
        final words = _wordsIn(e);
        out.add((
          words.isNotEmpty
              ? '$kind "$words"'
              : kind == 'text'
              ? 'icon'
              : kind,
          e,
        ));
      }
      e.visitChildElements(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildElements(visit);
    return out;
  }

  /// The tree as [_scan] last saw it. Dropped at the start of every frame.
  List<(String, Element)>? _scanned;

  /// What is visible before the action, each to be followed from here. A thing
  /// whose words nothing shares is followed through a swap too.
  Map<String, Finder> _onScreen() {
    final scan = _scan();
    final counts = <String, int>{};
    for (final (name, _) in scan) {
      counts[name] = (counts[name] ?? 0) + 1;
    }
    final out = <String, Finder>{};
    for (final (base, e) in scan) {
      final ro = e.findRenderObject();
      if (ro == null || !ro.attached) continue;
      if (!_sampleRenderObject(e, ro, 0).visible) continue;
      var name = base;
      for (var n = 2; out.containsKey(name); n++) {
        name = '$base #$n';
      }
      out[name] = _SameThing(e, () {
        if (counts[base] != 1 || !base.endsWith('"')) return const [];
        return [
          for (final (other, o) in _scanned ??= _scan())
            if (other == base) o,
        ];
      });
    }
    return out;
  }

  static final _iconLetters = RegExp(
    r'[\u{E000}-\u{F8FF}\u{F0000}-\u{10FFFD}]',
    unicode: true,
  );

  static String _wordsIn(Element element) {
    var words = '';
    void visit(Element e) {
      if (words.isNotEmpty) return;
      final widget = e.widget;
      if (widget is RichText) {
        words = widget.text
            .toPlainText(includePlaceholders: false)
            .replaceAll(_iconLetters, '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      } else {
        e.visitChildElements(visit);
      }
    }

    visit(element);
    return words.length > 24 ? '${words.substring(0, 24)}…' : words;
  }

  /// What went wrong in the same frame is one finding: the thing that moved
  /// furthest, with a count of the rest. Something with words goes first if it
  /// moved at least half as far, because it can be found on the page. A
  /// button's own words are part of the button.
  void _foldTogether(List<LayoutFinding> findings) {
    final groups = <String, List<LayoutFinding>>{};
    for (final f in findings) {
      (groups['${f.kind.name} ${f.atMs}'] ??= []).add(f);
    }
    Element elementOf(LayoutFinding f) =>
        (watched[f.element]! as _SameThing).element;
    findings.clear();
    for (final group in groups.values) {
      final elements = {for (final f in group) elementOf(f)};
      final whole = [
        for (final f in group)
          if (!_isInside(elementOf(f), elements)) f,
      ];
      LayoutFinding furthest(Iterable<LayoutFinding> from) =>
          from.reduce((a, b) => b.edges.far > a.edges.far ? b : a);
      final first = furthest(whole);
      final named = whole.where(
        (f) => f.element.contains('"') && f.edges.far * 2 >= first.edges.far,
      );
      findings.add(
        (named.isEmpty ? first : furthest(named))._with(
          alsoMoved: whole.length - 1,
        ),
      );
    }
  }

  static bool _isInside(Element element, Set<Element> others) {
    if (!element.mounted) return false;
    var inside = false;
    element.visitAncestorElements((a) {
      inside = others.contains(a);
      return !inside;
    });
    return inside;
  }

  bool _captureFrame(Map<String, List<_FrameSnapshot>> samples, int timeMs) {
    _scanned = null;
    var anyChanged = false;
    for (final entry in watched.entries) {
      final list = samples[entry.key]!;
      final snapshot = _FrameSnapshot(
        timeMs,
        _sampleAll(entry.key, entry.value, timeMs),
      );
      if (snapshot.matches.isNotEmpty) _found.add(entry.key);
      if (list.isNotEmpty && _snapshotChanged(list.last, snapshot)) {
        anyChanged = true;
      }
      list.add(snapshot);
    }
    return anyChanged;
  }

  bool _snapshotChanged(_FrameSnapshot a, _FrameSnapshot b) {
    if (a.matches.length != b.matches.length) return true;
    for (var i = 0; i < a.matches.length; i++) {
      final ma = a.matches[i];
      final mb = b.matches[i];
      if (!identical(ma.identity, mb.identity)) return true;
      if (ma.visible != mb.visible) return true;
      if ((ma.opacity - mb.opacity).abs() > 0.005) return true;
      if (ma.rect != null && mb.rect != null) {
        if (rectDelta(ma.rect!, mb.rect!) > 0.1) return true;
      } else if (ma.rect != mb.rect) {
        return true;
      }
    }
    return false;
  }

  List<ElementFrameSample> _sampleAll(String name, Finder finder, int timeMs) {
    final List<Element> elements;
    try {
      elements = finder.evaluate().toList(growable: false);
    } on StateError {
      return const <ElementFrameSample>[];
    }
    if (elements.isEmpty) return const <ElementFrameSample>[];

    final out = <ElementFrameSample>[];
    for (final e in elements) {
      if (!e.mounted) continue;
      final ro = e.findRenderObject();
      if (ro == null || !ro.attached) continue;
      if (_everything) _noteScroll(name, e);
      out.add(_sampleRenderObject(e, ro, timeMs));
    }
    return out;
  }

  ElementFrameSample _sampleRenderObject(
    Element element,
    RenderObject ro,
    int timeMs,
  ) {
    final state = element is StatefulElement ? element.state : null;
    if (ro is RenderBox && !ro.hasSize) {
      return ElementFrameSample(
        timeMs: timeMs,
        visible: false,
        opacity: 0,
        rect: null,
        clippedRect: null,
        element: element,
        state: state,
      );
    }

    final baseRect = ro is RenderBox ? Offset.zero & ro.size : ro.paintBounds;
    var globalRect = baseRect;
    final toScreen = Matrix4.identity();
    var clippedRect = baseRect;
    var opacity = 1.0;
    var offstage = false;

    RenderObject? node = ro;
    while (node != null) {
      if (node is RenderOpacity) opacity *= node.opacity;
      if (node is RenderAnimatedOpacity) opacity *= node.opacity.value;
      if (node is RenderSliverOpacity) opacity *= node.opacity;
      if (node is RenderSliverAnimatedOpacity) opacity *= node.opacity.value;
      if (node is RenderOffstage && node.offstage) {
        offstage = true;
        opacity = 0.0;
      }

      final parent = node.parent;
      if (parent != null) {
        if (parent is! RenderView) {
          final matrix = Matrix4.identity();
          parent.applyPaintTransform(node, matrix);
          globalRect = MatrixUtils.transformRect(matrix, globalRect);
          toScreen.setFrom(matrix.multiplied(toScreen));
          if (!clippedRect.isEmpty) {
            clippedRect = MatrixUtils.transformRect(matrix, clippedRect);
          }
        }
        if (!clippedRect.isEmpty) {
          final clip = _clipBoundsOf(parent, node);
          if (clip != null) {
            clippedRect = clippedRect.intersect(clip);
            if (clippedRect.width <= 0.0 || clippedRect.height <= 0.0) {
              clippedRect = Rect.zero;
            }
          }
        }
      }
      node = parent;
    }

    // A turned box needs more room, but a thing that turns on the spot has not
    // moved: it is measured by its middle and its own size.
    final m = toScreen.storage;
    if (m[1].abs() > 0.001 || m[4].abs() > 0.001) {
      globalRect = Rect.fromCenter(
        center: MatrixUtils.transformPoint(toScreen, baseRect.center),
        width: baseRect.width * math.sqrt(m[0] * m[0] + m[1] * m[1]),
        height: baseRect.height * math.sqrt(m[4] * m[4] + m[5] * m[5]),
      );
    }

    final clippedAway = clippedRect.isEmpty;
    final visible =
        !offstage &&
        opacity >= minVisibleOpacity &&
        !clippedAway &&
        !globalRect.isEmpty;

    return ElementFrameSample(
      timeMs: timeMs,
      visible: visible,
      opacity: opacity,
      rect: globalRect,
      clippedRect: clippedRect,
      element: element,
      state: state,
    );
  }

  /// What [parent] shows of [child], in its own coordinates, or null if it cuts
  /// nothing off.
  static Rect? _clipBoundsOf(RenderObject parent, RenderObject child) =>
      parent is RenderView
      ? Offset.zero & parent.size
      : parent.describeApproximatePaintClip(child);

  List<LayoutFinding> _analyze(
    String actionName,
    String elementName,
    List<_FrameSnapshot> snapshots,
  ) {
    if (snapshots.length < 2) return const <LayoutFinding>[];
    final out = <LayoutFinding>[];

    // Group per-identity timelines across all frames.
    final tracks = <Object, List<ElementFrameSample?>>{};
    final identityOrder = <Object>[];
    for (var i = 0; i < snapshots.length; i++) {
      for (final m in snapshots[i].matches) {
        final id = m.identity;
        var track = tracks[id];
        if (track == null) {
          track = List<ElementFrameSample?>.filled(snapshots.length, null);
          tracks[id] = track;
          identityOrder.add(id);
        }
        track[i] = m;
      }
    }

    // 1. Flash (across all identities): visible -> empty (>= 1 frame) -> visible.
    int? firstVisibleIdx;
    int? hiddenStartIdx;
    var hiddenFrames = 0;
    for (var i = 0; i < snapshots.length; i++) {
      final hasVisible = snapshots[i].matches.any(
        (m) => m.visible && m.rect != null,
      );
      if (hasVisible) {
        if (hiddenStartIdx != null) {
          final durMs = math.max(
            frameStep.inMilliseconds * hiddenFrames,
            snapshots[i].timeMs - snapshots[hiddenStartIdx].timeMs,
          );
          out.add(
            LayoutFinding(
              action: actionName,
              element: elementName,
              kind: LayoutFindingKind.flash,
              distanceDp: 0,
              durationMs: durMs,
              atMs: snapshots[hiddenStartIdx].timeMs,
              detail: '$hiddenFrames hidden frame(s)',
            ),
          );
          break;
        }
        firstVisibleIdx ??= i;
      } else if (firstVisibleIdx != null) {
        hiddenStartIdx ??= i;
        hiddenFrames++;
      }
    }

    // 2. Hand-over (`handOff`): one identity leaves, another comes.
    // Allowed when the two fade across each other, or when the new one stands
    // within [thresholdDp] of the old. Hard cut + > 1 dp edge diff => handOff.
    final lifespans = <_IdentitySpan>[];
    for (final id in identityOrder) {
      final track = tracks[id]!;
      int? firstVis;
      int? lastVis;
      for (var i = 0; i < track.length; i++) {
        final s = track[i];
        if (s != null && s.visible && s.rect != null) {
          firstVis ??= i;
          lastVis = i;
        }
      }
      if (firstVis != null && lastVis != null) {
        lifespans.add(
          _IdentitySpan(
            identity: id,
            firstVisibleIdx: firstVis,
            lastVisibleIdx: lastVis,
            firstVisible: track[firstVis]!,
            lastVisible: track[lastVis]!,
            track: track,
          ),
        );
      }
    }

    if (lifespans.length >= 2) {
      for (var a = 0; a < lifespans.length; a++) {
        final leaving = lifespans[a];
        // Leaving identity must actually leave before the recording ends.
        if (leaving.lastVisibleIdx >= snapshots.length - 1) continue;

        // Find the earliest incoming identity that arrives after leaving's start
        // and outlives leaving.
        _IdentitySpan? incoming;
        for (var b = 0; b < lifespans.length; b++) {
          if (a == b) continue;
          final cand = lifespans[b];
          if (cand.firstVisibleIdx <= leaving.firstVisibleIdx) continue;
          if (cand.lastVisibleIdx <= leaving.lastVisibleIdx) continue;
          if (incoming == null ||
              cand.firstVisibleIdx < incoming.firstVisibleIdx) {
            incoming = cand;
          }
        }
        if (incoming == null) continue;

        // Cross-fade check: fine if they overlap in visibility, or if leaving
        // faded out or incoming faded in.
        final overlapped = incoming.firstVisibleIdx <= leaving.lastVisibleIdx;
        final leavingFaded = leaving.lastVisible.opacity < 0.95;
        final incomingFaded = incoming.firstVisible.opacity < 0.95;
        if (overlapped || leavingFaded || incomingFaded) continue;

        final oldRect = leaving.lastVisible.rect!;
        final newRect = incoming.firstVisible.rect!;
        final delta = rectDelta(oldRect, newRect);
        if (delta > thresholdDp) {
          final edges = EdgeDeltas.between(oldRect, newRect);
          out.add(
            LayoutFinding(
              action: actionName,
              element: elementName,
              kind: LayoutFindingKind.handOff,
              distanceDp: delta,
              durationMs: math.max(
                frameStep.inMilliseconds,
                incoming.firstVisible.timeMs - leaving.lastVisible.timeMs,
              ),
              atMs: incoming.firstVisible.timeMs,
              edges: edges,
              detail:
                  'hard cut ${leaving.identity.runtimeType} -> '
                  '${incoming.identity.runtimeType}',
            ),
          );
          break;
        }
      }
    }

    // 3. Per-identity motion checks: jump, wobble, secondMove, late, and glides.
    for (final id in identityOrder) {
      _analyzeIdentity(
        actionName: actionName,
        elementName: elementName,
        track: tracks[id]!,
        out: out,
      );
    }

    return out;
  }

  void _analyzeIdentity({
    required String actionName,
    required String elementName,
    required List<ElementFrameSample?> track,
    required List<LayoutFinding> out,
  }) {
    final visibleIndices = <int>[
      for (var i = 0; i < track.length; i++)
        if (track[i] != null && track[i]!.visible && track[i]!.rect != null) i,
    ];
    if (visibleIndices.length < 2) return;

    // Pairwise steps between consecutive frames where THIS identity is visible.
    final steps = List<double>.filled(track.length, 0.0);
    for (var i = 1; i < track.length; i++) {
      final prev = track[i - 1];
      final curr = track[i];
      if (prev != null &&
          curr != null &&
          prev.visible &&
          curr.visible &&
          prev.rect != null &&
          curr.rect != null) {
        steps[i] = rectDelta(prev.rect!, curr.rect!);
      }
    }

    const moveEps = 0.25;
    final last = track.length - 1;
    // Still going in the last frame, so nobody knows yet where it was headed. If
    // no time went by in that frame it was no animation, and can be judged.
    final unfinished =
        _cutShort &&
        steps[last] > moveEps &&
        track[last]!.timeMs > track[last - 1]!.timeMs;

    // Jump: moved or resized > 1 dp in one frame with no animated path.
    _Move? jump;
    // The same, with nothing moving for two frames on either side of it.
    _Move? cliff;

    // How far it moved in frame [i], if that is right beside frame [at]. Frames
    // are further apart than that only where nothing was animating, and it has
    // no sample in a frame it was not on screen for.
    double stepBeside(int at, int i) {
      final beside = i < 1 || i > last ? null : track[i];
      if (beside == null) return 0;
      final apart = (beside.timeMs - track[at]!.timeMs).abs();
      return apart > frameStep.inMilliseconds * 2 ? 0 : steps[i];
    }

    for (var i = 1; i < track.length; i++) {
      final step = steps[i];
      if (step <= thresholdDp || (unfinished && i == last)) continue;
      final prevStep = stepBeside(i, i - 1);
      final nextStep = stepBeside(i, i + 1);
      final neighborMax = math.max(prevStep, nextStep);
      if (step > 3.0 * neighborMax) {
        final move = (
          dp: step,
          ms: track[i]!.timeMs,
          edges: EdgeDeltas.between(track[i - 1]!.rect!, track[i]!.rect!),
          frames: 1,
          detail:
              'step=${step.toStringAsFixed(1)}dp, '
              'neighbors=(${prevStep.toStringAsFixed(1)}, '
              '${nextStep.toStringAsFixed(1)})',
        );
        if (step > (jump?.dp ?? 0)) jump = move;
        if (step > (cliff?.dp ?? 0) &&
            [
              i - 2,
              i - 1,
              i + 1,
              i + 2,
            ].every((j) => stepBeside(i, j) <= moveEps)) {
          cliff = move;
        }
      }
    }
    // The jump is found after the phases below are walked (a short phase is one
    // too), and added there.

    // Wobble: ends where it began (<= 1 dp) but strayed > 1 dp along the way.
    final startFrame = track[visibleIndices.first]!;
    final endFrame = track[visibleIndices.last]!;
    final netDelta = rectDelta(startFrame.rect!, endFrame.rect!);
    LayoutFinding? wobble;
    if (netDelta <= thresholdDp) {
      var maxExcursion = 0.0;
      var wobbleEdges = EdgeDeltas.zero;
      int? firstStrayMs;
      int? lastStrayMs;
      for (final idx in visibleIndices) {
        final d = rectDelta(startFrame.rect!, track[idx]!.rect!);
        if (d > thresholdDp) {
          firstStrayMs ??= track[idx]!.timeMs;
          lastStrayMs = track[idx]!.timeMs;
          if (d > maxExcursion) {
            maxExcursion = d;
            wobbleEdges = EdgeDeltas.between(
              startFrame.rect!,
              track[idx]!.rect!,
            );
          }
        }
      }
      if (maxExcursion > thresholdDp && firstStrayMs != null) {
        wobble = LayoutFinding(
          action: actionName,
          element: elementName,
          kind: LayoutFindingKind.wobble,
          distanceDp: maxExcursion,
          durationMs: math.max(
            frameStep.inMilliseconds,
            (lastStrayMs! - firstStrayMs) + frameStep.inMilliseconds,
          ),
          atMs: firstStrayMs,
          edges: wobbleEdges,
          detail:
              'strayed ${maxExcursion.toStringAsFixed(1)}dp, '
              'net=${netDelta.toStringAsFixed(1)}dp',
        );
      }
    }

    // Second move: came to rest (2 still frames in a row)
    // after a move phase (> 1 dp), then moved again (> 1 dp).
    // Also tracks multi-frame glides for reduced-motion verification.
    const restFramesRequired = 2;
    var phaseCount = 0;
    var inMove = false;
    Rect? phaseStartRect;
    var phasePeakDelta = 0.0;
    var phasePeakEdges = EdgeDeltas.zero;
    var phaseMovingFrames = 0;
    var phaseStartIndex = 0;
    var phaseLongestStep = 0.0;
    var phaseFirstMoveMs = 0;
    var stillRun = 0;
    var hasRestedAfterFirstPhase = false;
    var secondMoveDp = 0.0;
    var secondMoveEdges = EdgeDeltas.zero;
    var secondMoveAtMs = 0;
    var secondMoveEndMs = 0;

    // How many frames up to [end] the element was already on this path in,
    // unseen: steps in keeping with [longest], the longest one seen, with no
    // rest between.
    int unseenPathFramesBefore(int end, double longest) {
      var frames = 0;
      for (var i = end; i >= 1; i--) {
        final prev = track[i - 1];
        final curr = track[i];
        if (prev?.rect == null || curr?.rect == null) break;
        if (prev!.visible && curr!.visible) break;
        final step = rectDelta(prev.rect!, curr!.rect!);
        if (step <= moveEps || step * 3 < longest) break;
        frames++;
      }
      return frames;
    }

    // The same, for one that went on moving after it was out of sight.
    int unseenPathFramesAfter(int start, double longest) {
      var frames = 0;
      for (var i = start; i < track.length; i++) {
        final prev = track[i - 1];
        final curr = track[i];
        if (prev?.rect == null || curr?.rect == null) break;
        if (prev!.visible && curr!.visible) break;
        final step = rectDelta(prev.rect!, curr!.rect!);
        if (step <= moveEps || step * 3 < longest) break;
        frames++;
      }
      return frames;
    }

    void finishMovePhase({bool judge = true}) {
      if (phasePeakDelta > thresholdDp) {
        phaseCount++;
        final pathFrames =
            phaseMovingFrames +
            unseenPathFramesBefore(phaseStartIndex, phaseLongestStep) +
            unseenPathFramesAfter(
              phaseStartIndex + phaseMovingFrames + 1,
              phaseLongestStep,
            );
        if (judge &&
            phasePeakDelta > shortPhaseDp &&
            pathFrames < shortPhaseFrames &&
            phasePeakDelta > (jump?.dp ?? 0)) {
          jump = (
            dp: phasePeakDelta,
            ms: phaseFirstMoveMs,
            edges: phasePeakEdges,
            frames: phaseMovingFrames,
            detail:
                'moved ${phasePeakDelta.toStringAsFixed(1)}dp in '
                '$phaseMovingFrames frame(s)',
          );
        }
        if (pathFrames >= shortPhaseFrames) {
          _allGlides.add(
            LayoutGlide(
              action: actionName,
              element: elementName,
              distanceDp: phasePeakDelta,
              movingFrames: pathFrames,
              atMs: phaseFirstMoveMs,
              edges: phasePeakEdges,
            ),
          );
        }
      }
      inMove = false;
      phaseStartRect = null;
      phasePeakDelta = 0.0;
      phasePeakEdges = EdgeDeltas.zero;
      phaseMovingFrames = 0;
      phaseLongestStep = 0.0;
    }

    for (var i = 1; i < track.length; i++) {
      final prev = track[i - 1];
      final curr = track[i];
      if (prev == null ||
          curr == null ||
          !prev.visible ||
          !curr.visible ||
          prev.rect == null ||
          curr.rect == null) {
        if (inMove) finishMovePhase();
        continue;
      }
      final step = steps[i];
      if (step > moveEps) {
        if (!inMove) {
          inMove = true;
          phaseStartRect = prev.rect;
          phasePeakDelta = step;
          phasePeakEdges = EdgeDeltas.between(prev.rect!, curr.rect!);
          phaseMovingFrames = 1;
          phaseStartIndex = i - 1;
          phaseLongestStep = step;
          phaseFirstMoveMs = curr.timeMs;
        } else {
          phaseMovingFrames++;
          phaseLongestStep = math.max(phaseLongestStep, step);
          final d = rectDelta(phaseStartRect!, curr.rect!);
          if (d > phasePeakDelta) {
            phasePeakDelta = d;
            phasePeakEdges = EdgeDeltas.between(phaseStartRect!, curr.rect!);
          }
        }
        stillRun = 0;
        if (hasRestedAfterFirstPhase && phasePeakDelta > thresholdDp) {
          if (secondMoveAtMs == 0) secondMoveAtMs = curr.timeMs;
          secondMoveEndMs = curr.timeMs;
          if (phasePeakDelta > secondMoveDp) {
            secondMoveDp = phasePeakDelta;
            secondMoveEdges = phasePeakEdges;
          }
        }
      } else {
        if (inMove) finishMovePhase();
        stillRun++;
        if (phaseCount >= 1 && stillRun >= restFramesRequired) {
          hasRestedAfterFirstPhase = true;
        }
      }
    }
    if (inMove) finishMovePhase(judge: !unfinished);

    // Told once: halfway, a shake can look like a jump, and something that jumped
    // away and back later has jumped.
    if (_everything && wobble != null) {
      jump = cliff;
      if (jump != null) wobble = null;
    }
    if (wobble != null) out.add(wobble);
    if (jump case final jump?) {
      out.add(
        LayoutFinding(
          action: actionName,
          element: elementName,
          kind: LayoutFindingKind.jump,
          distanceDp: jump.dp,
          durationMs: frameStep.inMilliseconds * jump.frames,
          atMs: jump.ms,
          edges: jump.edges,
          detail: jump.detail,
        ),
      );
    }

    if (secondMoveDp > thresholdDp) {
      out.add(
        LayoutFinding(
          action: actionName,
          element: elementName,
          kind: LayoutFindingKind.secondMove,
          distanceDp: secondMoveDp,
          durationMs: math.max(
            frameStep.inMilliseconds,
            (secondMoveEndMs - secondMoveAtMs) + frameStep.inMilliseconds,
          ),
          atMs: secondMoveAtMs,
          edges: secondMoveEdges,
          detail: 'second move ${secondMoveDp.toStringAsFixed(1)}dp',
        ),
      );
    }

    // Late: first moved more than [lateThresholdMs] after the action (or after
    // first appearing if it appeared after t=0).
    var maxFromStart = 0.0;
    var lateEdges = EdgeDeltas.zero;
    int? firstMotionMs;
    for (var k = 1; k < visibleIndices.length; k++) {
      final prev = track[visibleIndices[k - 1]]!;
      final curr = track[visibleIndices[k]]!;
      final step = rectDelta(prev.rect!, curr.rect!);
      final fromStart = rectDelta(startFrame.rect!, curr.rect!);
      if (fromStart > maxFromStart) {
        maxFromStart = fromStart;
        lateEdges = EdgeDeltas.between(startFrame.rect!, curr.rect!);
      }
      if (firstMotionMs == null && (step > moveEps || fromStart > moveEps)) {
        firstMotionMs = curr.timeMs;
      }
    }
    final lateAfter = lateThresholdMs;
    if (lateAfter != null &&
        maxFromStart > thresholdDp &&
        firstMotionMs != null &&
        (firstMotionMs - startFrame.timeMs) > lateAfter) {
      out.add(
        LayoutFinding(
          action: actionName,
          element: elementName,
          kind: LayoutFindingKind.late,
          distanceDp: maxFromStart,
          durationMs: firstMotionMs - startFrame.timeMs,
          atMs: firstMotionMs,
          edges: lateEdges,
          detail:
              'first moved at ${firstMotionMs}ms '
              '(+${firstMotionMs - startFrame.timeMs}ms > ${lateAfter}ms)',
        ),
      );
    }
  }

  /// Max edge/size difference in logical pixels between two rects.
  static double rectDelta(Rect a, Rect b) {
    return math.max(
      math.max(
        math.max((a.left - b.left).abs(), (a.top - b.top).abs()),
        math.max((a.right - b.right).abs(), (a.bottom - b.bottom).abs()),
      ),
      math.max((a.width - b.width).abs(), (a.height - b.height).abs()),
    );
  }

  /// An exception during a recorded action fails the test at once, a layout
  /// overflow included: a row that overflows while it moves is a defect people
  /// see (the yellow-and-black stripes), never noise to drain.
  static void _failOnException(WidgetController tester, String actionName) {
    if (tester is! WidgetTester) return;
    final e = tester.takeException();
    if (e != null) {
      throw TestFailure('Exception during recorded action "$actionName": $e');
    }
  }
}

class _IdentitySpan {
  const _IdentitySpan({
    required this.identity,
    required this.firstVisibleIdx,
    required this.lastVisibleIdx,
    required this.firstVisible,
    required this.lastVisible,
    required this.track,
  });

  final Object identity;
  final int firstVisibleIdx;
  final int lastVisibleIdx;
  final ElementFrameSample firstVisible;
  final ElementFrameSample lastVisible;
  final List<ElementFrameSample?> track;
}

/// A move that was too quick to follow.
typedef _Move = ({
  double dp,
  int ms,
  EdgeDeltas edges,
  int frames,
  String detail,
});

/// Follows one element, and whatever takes its place under the same name.
class _SameThing extends Finder {
  _SameThing(this.element, this.sameName);

  final Element element;
  final Iterable<Element> Function() sameName;

  @override
  Iterable<Element> get allCandidates => {
    if (element.mounted) element,
    ...sameName(),
  };

  @override
  Iterable<Element> findInCandidates(Iterable<Element> candidates) =>
      candidates;

  @override
  String describeMatch(Plurality plurality) => 'one element';

  @override
  // Finder still asks for it.
  // ignore: deprecated_member_use
  String get description => 'one element';
}

/// Runs [action] and fails if any text or button that was on screen jumps,
/// wobbles, moves twice, is swapped for a copy elsewhere, or vanishes for a
/// frame.
///
/// Smooth motion passes. List what is meant to move in [ignore].
Future<void> expectHoldsStill(
  WidgetTester tester,
  Future<void> Function() action, {
  List<Finder> ignore = const [],
}) async {
  final recorder = LayoutRecorder.everything(ignore: ignore);
  final findings = await recorder.record(tester, '', action);
  if (findings.isEmpty) return;
  fail(describeFindings(findings));
}

/// What a failing test prints.
String describeFindings(List<LayoutFinding> findings) => [
  'Something moved that should have held still:',
  for (final f in findings) ...['  $f', if (f.path.isNotEmpty) '  ${f.path}'],
].join('\n');
