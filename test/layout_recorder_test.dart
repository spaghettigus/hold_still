// Proves every rule of LayoutRecorder on small made-up widgets:
// one case it MUST report, one case it MUST NOT report, for each rule:
// - jump (+ signed edge reporting) vs smooth glide
// - wobble vs clean one-way move
// - secondMove vs single continuous move
// - late vs immediate move
// - handOff (hard cut with >1dp edge shift) vs cross-fade hand-over
// - handOff: remount within <=1dp raises nothing
// - flash (empty frame between visible frames) vs unbroken visibility
// - opacity < 0.05 weighting: jump while opacity < 0.05 raises nothing vs >= 0.05
// - clips count: jump while fully clipped away raises nothing vs partially visible
// - a short phase: more than 2 dp in fewer than 4 frames is a jump, whatever its shape
// - a path begun before the element could be seen counts its frames from there,
//   and an unseen drift before a snap does not
// - two still frames end a phase: a move after them is a second move
// - the loop listens while a frame is scheduled, past an 300 ms entrance
// - an exception (an overflow too) during a recorded action fails the test
// - a watched name no frame ever matched is reported by neverFound
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

import 'package:hold_still/hold_still.dart';

import 'support/test_app.dart';

void main() {
  const boxKey = ValueKey<String>('target');
  const triggerKey = ValueKey<String>('trigger');

  Map<String, Finder> watched() => {'box': find.byKey(boxKey)};

  group('jump + edge reporting', () {
    testWidgets('reports jump with signed edges on single-frame move', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _JumpHost()));
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'jump',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.jump));
      final jump = findings.firstWhere((f) => f.kind == LayoutFindingKind.jump);
      expect(jump.distanceDp, closeTo(50, 0.5));
      expect(jump.edges.top, closeTo(50, 0.5));
      expect(jump.edges.bottom, closeTo(50, 0.5));
      expect(jump.edges.left, closeTo(0, 0.1));
      expect(jump.edges.right, closeTo(0, 0.1));
      expect(jump.toString(), contains('50 px down'));
    });

    testWidgets('does not report jump on smoothly animated move', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _SmoothMoveHost()));
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'animate',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings, isEmpty);
      expect(recorder.glides, isNotEmpty);
    });
  });

  group('wobble', () {
    testWidgets('reports wobble when element strays >1dp and returns', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _WobbleHost()));
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'wobble',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.wobble));
      final wobble = findings.firstWhere(
        (f) => f.kind == LayoutFindingKind.wobble,
      );
      expect(wobble.distanceDp, greaterThan(10));
      expect(wobble.edges.top, greaterThan(10));
    });

    testWidgets('does not report wobble when element stays steady', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _SteadyHost()));
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'steady',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings, isEmpty);
    });
  });

  group('secondMove', () {
    testWidgets('reports secondMove when element rests then moves again', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _SecondMoveHost()));
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'double',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(
        findings.map((f) => f.kind),
        contains(LayoutFindingKind.secondMove),
      );
      final sm = findings.firstWhere(
        (f) => f.kind == LayoutFindingKind.secondMove,
      );
      expect(sm.edges.top, greaterThan(20));
    });

    testWidgets('does not report secondMove on one continuous move', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _SmoothMoveHost()));
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'single',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings, isEmpty);
    });
  });

  group('late', () {
    testWidgets('reports late when first motion starts >120ms after action', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _LateHost()));
      final recorder = LayoutRecorder(watched(), lateThresholdMs: 120);
      final findings = await recorder.record(
        tester,
        'late',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.late));
      final lateFinding = findings.firstWhere(
        (f) => f.kind == LayoutFindingKind.late,
      );
      expect(lateFinding.atMs, greaterThan(120));
      expect(lateFinding.edges.top, closeTo(40, 1.0));
    });

    testWidgets('does not report late when motion starts immediately', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _SmoothMoveHost()));
      final recorder = LayoutRecorder(watched(), lateThresholdMs: 120);
      final findings = await recorder.record(
        tester,
        'immediate',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings, isEmpty);
    });
  });

  group('handOff and remount', () {
    testWidgets(
      'reports handOff on hard cut between identities whose edges differ >1dp',
      (tester) async {
        await tester.pumpWidget(
          const TestApp(home: _HardCutHandOffHost(shiftDp: 32)),
        );
        final recorder = LayoutRecorder({'box': find.byType(_StatefulBox)});
        final findings = await recorder.record(
          tester,
          'hard_cut',
          () => tester.tap(find.byKey(triggerKey)),
        );
        expect(findings.map((f) => f.kind), [LayoutFindingKind.handOff]);
        expect(findings.single.distanceDp, closeTo(32, 0.5));
        expect(findings.single.edges.top, closeTo(32, 0.5));
      },
    );

    testWidgets(
      'does not report handOff when remounted identity stands within 1dp',
      (tester) async {
        await tester.pumpWidget(
          const TestApp(home: _HardCutHandOffHost(shiftDp: 0.5)),
        );
        final recorder = LayoutRecorder({'box': find.byType(_StatefulBox)});
        final findings = await recorder.record(
          tester,
          'same_spot_remount',
          () => tester.tap(find.byKey(triggerKey)),
        );
        expect(findings, isEmpty);
      },
    );

    testWidgets(
      'does not report handOff, jump, or secondMove when two identities cross-fade',
      (tester) async {
        await tester.pumpWidget(const TestApp(home: _CrossFadeHandOffHost()));
        final recorder = LayoutRecorder({'box': find.byType(_StatefulBox)});
        final findings = await recorder.record(
          tester,
          'cross_fade',
          () => tester.tap(find.byKey(triggerKey)),
        );
        expect(findings, isEmpty);
      },
    );
  });

  group('flash', () {
    testWidgets('reports flash when no match is visible for >=1 frame', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _FlashHost()));
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'flash',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.flash));
    });

    testWidgets('does not report flash during cross-fade overlap', (
      tester,
    ) async {
      await tester.pumpWidget(const TestApp(home: _CrossFadeHandOffHost()));
      final recorder = LayoutRecorder({'box': find.byType(_StatefulBox)});
      final findings = await recorder.record(
        tester,
        'no_flash',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings, isEmpty);
    });
  });

  group('opacity < 0.05 weighting', () {
    testWidgets('does not report jump while own opacity is under 0.05', (
      tester,
    ) async {
      await tester.pumpWidget(
        const TestApp(home: _LowOpacityJumpHost(opacity: 0.02)),
      );
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'low_opacity_jump',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings, isEmpty);
    });

    testWidgets('reports jump when own opacity is >= 0.05', (tester) async {
      await tester.pumpWidget(
        const TestApp(home: _LowOpacityJumpHost(opacity: 0.10)),
      );
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'visible_opacity_jump',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.jump));
    });
  });

  group('clips count', () {
    testWidgets('does not report jump while fully clipped away', (
      tester,
    ) async {
      await tester.pumpWidget(
        const TestApp(home: _ClippedJumpHost(clipWidth: 0)),
      );
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'fully_clipped_jump',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings, isEmpty);
    });

    testWidgets('reports jump when partially inside clip', (tester) async {
      await tester.pumpWidget(
        const TestApp(home: _ClippedJumpHost(clipWidth: 40)),
      );
      final recorder = LayoutRecorder(watched());
      final findings = await recorder.record(
        tester,
        'partially_visible_jump',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.jump));
    });
  });

  group('short phases, rest, listening, overflow, never found', () {
    late LayoutRecorder recorder;
    Future<List<LayoutFinding>> run(
      WidgetTester tester,
      List<double> tops, {
      int hiddenFrames = 0,
    }) async {
      await tester.pumpWidget(
        TestApp(home: _ScriptedHost(tops, hiddenFrames: hiddenFrames)),
      );
      recorder = LayoutRecorder(watched());
      return recorder.record(
        tester,
        'scripted',
        () => tester.tap(find.byKey(triggerKey)),
      );
    }

    testWidgets('two equal steps in two frames are a jump', (tester) async {
      // 20 + 20 dp in two frames: not a step 3x its neighbors, yet a snap.
      final findings = await run(tester, [0, 20, 40, 40, 40, 40]);
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.jump));
    });

    testWidgets('the same distance over six frames is not', (tester) async {
      final findings = await run(tester, [0, 7, 14, 21, 28, 34, 40, 40, 40]);
      expect(findings.where((f) => f.kind == LayoutFindingKind.jump), isEmpty);
    });

    // An element that fades in while it moves is seen for the last of its path
    // only. The path is as long as it is, seen or not.
    testWidgets('a path seen only for its last three frames is not a jump', (
      tester,
    ) async {
      final findings = await run(tester, [
        0, 10, 20, 30, 40, //
        50, 55, 58, 58, 58, 58,
      ], hiddenFrames: 4);
      expect(findings.where((f) => f.kind == LayoutFindingKind.jump), isEmpty);
      // A path is a glide, which reduced motion allows none of.
      expect(recorder.glides, hasLength(1));
    });

    // A drift too faint to see is not the start of the snap that follows it.
    for (final (what, hidden, tops) in <(String, int, List<double>)>[
      ('at once', 4, [0, .5, 1, 1.5, 2, 102, 142, 142, 142, 142]),
      ('over three frames', 2, [0, 1, 2, 52, 72, 82, 82, 82, 82]),
      ('after one faint step in sight', 3, [0, 1, 2, 3, 4, 54, 74, 74, 74, 74]),
    ]) {
      testWidgets('an unseen drift, then a snap $what, is a jump', (
        tester,
      ) async {
        final findings = await run(tester, tops, hiddenFrames: hidden);
        expect(findings.map((f) => f.kind), contains(LayoutFindingKind.jump));
        expect(recorder.glides, isEmpty);
      });
    }

    testWidgets('one that stood still until it was seen is', (tester) async {
      final findings = await run(tester, [
        0, 0, 0, 0, 0, //
        10, 15, 18, 18, 18, 18,
      ], hiddenFrames: 4);
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.jump));
    });

    testWidgets('one placed out of sight, then snapped twice, is', (
      tester,
    ) async {
      final findings = await run(tester, [
        0, 0, 0, 0, 100, //
        120, 140, 140, 140, 140,
      ], hiddenFrames: 4);
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.jump));
    });

    testWidgets('two still frames end a phase: the next move is a second', (
      tester,
    ) async {
      final findings = await run(tester, [
        0, 10, 20, 30, 40, 50, //
        50, 50, // two still frames
        60, 70, 80, 90, 100, 110, 110, 110, 110,
      ]);
      expect(
        findings.map((f) => f.kind),
        contains(LayoutFindingKind.secondMove),
      );
    });

    testWidgets('one still frame does not: it is one move', (tester) async {
      final findings = await run(tester, [
        0, 10, 20, 30, 40, 50, //
        50, // one still frame
        60, 70, 80, 90, 100, 110, 110, 110, 110,
      ]);
      expect(
        findings.map((f) => f.kind),
        isNot(contains(LayoutFindingKind.secondMove)),
      );
    });

    testWidgets('keeps listening while a frame is scheduled', (tester) async {
      // The target starts to move 600 ms after the action: past a
      // 300 ms entrance, and with a frame scheduled the whole while.
      await tester.pumpWidget(const TestApp(home: _LateStartHost()));
      final recorder = LayoutRecorder(watched(), lateThresholdMs: 120);
      final findings = await recorder.record(
        tester,
        'late_start',
        () => tester.tap(find.byKey(triggerKey)),
      );
      expect(findings.map((f) => f.kind), contains(LayoutFindingKind.late));
    });

    testWidgets('an overflow during the action fails the test', (tester) async {
      await tester.pumpWidget(const TestApp(home: _OverflowHost()));
      final recorder = LayoutRecorder(watched());
      Object? caught;
      try {
        await recorder.record(
          tester,
          'overflow',
          () => tester.tap(find.byKey(triggerKey)),
        );
      } on TestFailure catch (e) {
        caught = e;
      }
      expect(caught.toString(), contains('overflowed'));
    });

    testWidgets('neverFound names what no frame matched', (tester) async {
      await tester.pumpWidget(const TestApp(home: _SteadyHost()));
      final recorder = LayoutRecorder({
        'box': find.byKey(boxKey),
        'ghost': find.byKey(const ValueKey<String>('ghost')),
      });
      await recorder.record(tester, 'idle', () async {});
      expect(recorder.neverFound, ['ghost']);
    });
  });
}

/// Moves a target to each of [tops] in turn, one a frame, once triggered.
class _ScriptedHost extends StatefulWidget {
  const _ScriptedHost(this.tops, {this.hiddenFrames = 0});
  final List<double> tops;

  /// How many of the first [tops] are drawn too faint to see.
  final int hiddenFrames;

  @override
  State<_ScriptedHost> createState() => _ScriptedHostState();
}

class _ScriptedHostState extends State<_ScriptedHost> {
  int _i = 0;

  void _step(Duration _) {
    if (!mounted || _i >= widget.tops.length - 1) return;
    setState(() => _i++);
    WidgetsBinding.instance.addPostFrameCallback(_step);
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => TestPage(
    body: Stack(
      children: [
        Positioned(
          left: 40,
          top: 40 + widget.tops[_i],
          child: Opacity(
            opacity: _i < widget.hiddenFrames ? 0.02 : 1,
            child: const SizedBox(
              key: ValueKey<String>('target'),
              width: 80,
              height: 40,
            ),
          ),
        ),
        Positioned(
          left: 40,
          bottom: 20,
          child: TestButton(
            key: const ValueKey<String>('trigger'),
            onPressed: () {
              WidgetsBinding.instance.addPostFrameCallback(_step);
              WidgetsBinding.instance.scheduleFrame();
            },
            child: const Text('Go'),
          ),
        ),
      ],
    ),
  );
}

/// Starts to move its target 600 ms after the tap, a frame always scheduled.
class _LateStartHost extends StatefulWidget {
  const _LateStartHost();

  @override
  State<_LateStartHost> createState() => _LateStartHostState();
}

class _LateStartHostState extends State<_LateStartHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TestPage(
    body: Stack(
      children: [
        AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) {
            // Still for the first 600 ms (0.43 of 1400), then a glide.
            final t = ((_ctrl.value - 0.43) / 0.57).clamp(0.0, 1.0);
            return Positioned(left: 40, top: 40 + t * 60, child: child!);
          },
          child: const SizedBox(
            key: ValueKey<String>('target'),
            width: 80,
            height: 40,
          ),
        ),
        Positioned(
          left: 40,
          bottom: 20,
          child: TestButton(
            key: const ValueKey<String>('trigger'),
            onPressed: _ctrl.forward,
            child: const Text('Go'),
          ),
        ),
      ],
    ),
  );
}

/// A row that overflows once triggered.
class _OverflowHost extends StatefulWidget {
  const _OverflowHost();

  @override
  State<_OverflowHost> createState() => _OverflowHostState();
}

class _OverflowHostState extends State<_OverflowHost> {
  bool _wide = false;

  @override
  Widget build(BuildContext context) => TestPage(
    body: Stack(
      children: [
        const Positioned(
          left: 40,
          top: 40,
          child: SizedBox(
            key: ValueKey<String>('target'),
            width: 80,
            height: 40,
          ),
        ),
        Positioned(
          left: 0,
          top: 120,
          width: 100,
          child: Row(children: [SizedBox(width: _wide ? 400 : 20, height: 10)]),
        ),
        Positioned(
          left: 40,
          bottom: 20,
          child: TestButton(
            key: const ValueKey<String>('trigger'),
            onPressed: () => setState(() => _wide = true),
            child: const Text('Go'),
          ),
        ),
      ],
    ),
  );
}

class _SteadyHost extends StatelessWidget {
  const _SteadyHost();

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          const Positioned(
            left: 40,
            top: 40,
            child: SizedBox(
              key: ValueKey<String>('target'),
              width: 80,
              height: 40,
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () {},
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmoothMoveHost extends StatefulWidget {
  const _SmoothMoveHost();

  @override
  State<_SmoothMoveHost> createState() => _SmoothMoveHostState();
}

class _SmoothMoveHostState extends State<_SmoothMoveHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) {
              final dy = Curves.easeInOut.transform(_ctrl.value) * 60;
              return Positioned(left: 40, top: 40 + dy, child: child!);
            },
            child: const SizedBox(
              key: ValueKey<String>('target'),
              width: 80,
              height: 40,
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () => _ctrl.forward(),
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _JumpHost extends StatefulWidget {
  const _JumpHost();

  @override
  State<_JumpHost> createState() => _JumpHostState();
}

class _JumpHostState extends State<_JumpHost> {
  double _top = 40;

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          Positioned(
            left: 40,
            top: _top,
            child: const SizedBox(
              key: ValueKey<String>('target'),
              width: 80,
              height: 40,
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () => setState(() => _top = 90),
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _WobbleHost extends StatefulWidget {
  const _WobbleHost();

  @override
  State<_WobbleHost> createState() => _WobbleHostState();
}

class _WobbleHostState extends State<_WobbleHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) {
              final t = _ctrl.value;
              final dy = (t < 0.5 ? t * 2 : (1 - t) * 2) * 24;
              return Positioned(left: 40, top: 40 + dy, child: child!);
            },
            child: const SizedBox(
              key: ValueKey<String>('target'),
              width: 80,
              height: 40,
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () => _ctrl.forward(),
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecondMoveHost extends StatefulWidget {
  const _SecondMoveHost();

  @override
  State<_SecondMoveHost> createState() => _SecondMoveHostState();
}

class _SecondMoveHostState extends State<_SecondMoveHost>
    with TickerProviderStateMixin {
  late final AnimationController _first = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
  );
  late final AnimationController _second = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
  );

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    await _first.forward();
    await Future<void>.delayed(const Duration(milliseconds: 96));
    if (mounted) await _second.forward();
  }

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([_first, _second]),
            builder: (context, child) {
              final dy = _first.value * 30 + _second.value * 30;
              return Positioned(left: 40, top: 40 + dy, child: child!);
            },
            child: const SizedBox(
              key: ValueKey<String>('target'),
              width: 80,
              height: 40,
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: _run,
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LateHost extends StatefulWidget {
  const _LateHost();

  @override
  State<_LateHost> createState() => _LateHostState();
}

class _LateHostState extends State<_LateHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    await Future<void>.delayed(const Duration(milliseconds: 160));
    if (mounted) await _ctrl.forward();
  }

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) =>
                Positioned(left: 40, top: 40 + _ctrl.value * 40, child: child!),
            child: const SizedBox(
              key: ValueKey<String>('target'),
              width: 80,
              height: 40,
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: _run,
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatefulBox extends StatefulWidget {
  const _StatefulBox({this.height = 40, super.key});

  final double height;

  @override
  State<_StatefulBox> createState() => _StatefulBoxState();
}

class _StatefulBoxState extends State<_StatefulBox> {
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 80, height: widget.height);
}

class _HardCutHandOffHost extends StatefulWidget {
  const _HardCutHandOffHost({required this.shiftDp});

  final double shiftDp;

  @override
  State<_HardCutHandOffHost> createState() => _HardCutHandOffHostState();
}

class _HardCutHandOffHostState extends State<_HardCutHandOffHost> {
  int _epoch = 0;

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          Positioned(
            left: 40,
            top: 40 + (_epoch > 0 ? widget.shiftDp : 0),
            child: _StatefulBox(key: ValueKey<int>(_epoch)),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () => setState(() => _epoch++),
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CrossFadeHandOffHost extends StatefulWidget {
  const _CrossFadeHandOffHost();

  @override
  State<_CrossFadeHandOffHost> createState() => _CrossFadeHandOffHostState();
}

class _CrossFadeHandOffHostState extends State<_CrossFadeHandOffHost> {
  int _epoch = 0;

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          Positioned(
            left: 40,
            top: 40,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.topLeft,
                children: [...previousChildren, ?currentChild],
              ),
              child: _StatefulBox(
                key: ValueKey<int>(_epoch),
                height: _epoch == 0 ? 40 : 90,
              ),
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () => setState(() => _epoch++),
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlashHost extends StatefulWidget {
  const _FlashHost();

  @override
  State<_FlashHost> createState() => _FlashHostState();
}

class _FlashHostState extends State<_FlashHost> {
  bool _hidden = false;

  Future<void> _run() async {
    setState(() => _hidden = true);
    await Future<void>.delayed(const Duration(milliseconds: 48));
    if (mounted) setState(() => _hidden = false);
  }

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          Positioned(
            left: 40,
            top: 40,
            child: Opacity(
              opacity: _hidden ? 0 : 1,
              child: const SizedBox(
                key: ValueKey<String>('target'),
                width: 80,
                height: 40,
              ),
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: _run,
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LowOpacityJumpHost extends StatefulWidget {
  const _LowOpacityJumpHost({required this.opacity});

  final double opacity;

  @override
  State<_LowOpacityJumpHost> createState() => _LowOpacityJumpHostState();
}

class _LowOpacityJumpHostState extends State<_LowOpacityJumpHost> {
  double _top = 40;

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          Positioned(
            left: 40,
            top: _top,
            child: Opacity(
              opacity: widget.opacity,
              child: const SizedBox(
                key: ValueKey<String>('target'),
                width: 80,
                height: 40,
              ),
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () => setState(() => _top = 90),
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClippedJumpHost extends StatefulWidget {
  const _ClippedJumpHost({required this.clipWidth});

  final double clipWidth;

  @override
  State<_ClippedJumpHost> createState() => _ClippedJumpHostState();
}

class _ClippedJumpHostState extends State<_ClippedJumpHost> {
  double _top = 0;

  @override
  Widget build(BuildContext context) {
    return TestPage(
      body: Stack(
        children: [
          Positioned(
            left: 40,
            top: 40,
            width: widget.clipWidth,
            height: 120,
            child: ClipRect(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: _top,
                    child: const SizedBox(
                      key: ValueKey<String>('target'),
                      width: 80,
                      height: 40,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 40,
            top: 200,
            child: TestButton(
              key: const ValueKey<String>('trigger'),
              onPressed: () => setState(() => _top = 50),
              child: const Text('Go'),
            ),
          ),
        ],
      ),
    );
  }
}
