import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hold_still/hold_still.dart';

import 'support/test_app.dart';

/// Shows [before], and [after] once it is tapped.
class _Switch extends StatefulWidget {
  const _Switch({required this.before, required this.after, this.last});

  final Widget before;
  final Widget after;
  final Widget? last;

  @override
  State<_Switch> createState() => _SwitchState();
}

class _SwitchState extends State<_Switch> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TestButton(
        onPressed: () => setState(() => _on = true),
        child: const Text('Go'),
      ),
      if (_on) widget.after else widget.before,
      const Text('Below'),
      const Text('Further below'),
      ?widget.last,
    ],
  );
}

class _Slide extends StatefulWidget {
  const _Slide(this.curve);

  final Curve curve;

  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> {
  double _height = 20;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TestButton(
        onPressed: () => setState(() => _height = 120),
        child: const Text('Go'),
      ),
      AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: widget.curve,
        height: _height,
      ),
      const Text('Below'),
    ],
  );
}

class _Spinner extends StatefulWidget {
  const _Spinner();

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turn,
    child: const SizedBox(width: 20, height: 20),
  );
}

void main() {
  Future<List<LayoutFinding>> tapGo(
    WidgetTester tester,
    Widget home, {
    List<Finder> ignore = const [],
  }) async {
    await tester.pumpWidget(TestApp(home: home));
    final recorder = LayoutRecorder.everything(ignore: ignore);
    await recorder.record(tester, 'go', () => tester.tap(find.text('Go')));
    return recorder.findings;
  }

  testWidgets('finds a jump nobody named, once', (tester) async {
    final findings = await tapGo(
      tester,
      const _Switch(before: SizedBox(), after: SizedBox(height: 50)),
    );
    expect(findings.single.kind, LayoutFindingKind.jump);
    expect(findings.single.element, 'text "Below"');
    expect(findings.single.alsoMoved, 1);
  });

  testWidgets('says nothing when room was kept', (tester) async {
    final findings = await tapGo(
      tester,
      const _Switch(before: SizedBox(height: 50), after: SizedBox(height: 50)),
    );
    expect(findings, isEmpty);
  });

  testWidgets('leaves out what it is told to ignore', (tester) async {
    final findings = await tapGo(
      tester,
      const _Switch(before: SizedBox(), after: SizedBox(height: 50)),
      ignore: [find.text('Below'), find.text('Further below')],
    );
    expect(findings, isEmpty);
  });

  testWidgets('new text in the same room is not a finding', (tester) async {
    final findings = await tapGo(
      tester,
      const _Switch(
        before: SizedBox(key: ValueKey(1), height: 50, child: Text('Old')),
        after: SizedBox(key: ValueKey(2), height: 50, child: Text('New')),
      ),
    );
    expect(findings, isEmpty);
  });

  testWidgets('a smooth slide passes', (tester) async {
    expect(await tapGo(tester, const _Slide(Curves.easeOut)), isEmpty);
  });

  for (final (name, curve) in [
    ('overshoots', Curves.easeOutBack),
    ('springs', Curves.elasticOut),
  ]) {
    testWidgets('a slide that $name passes', (tester) async {
      expect(await tapGo(tester, _Slide(curve)), isEmpty);
    });
  }

  testWidgets('a bounce is reported, so it has to be ignored', (tester) async {
    expect(await tapGo(tester, const _Slide(Curves.bounceOut)), isNotEmpty);
    expect(
      await tapGo(
        tester,
        const _Slide(Curves.bounceOut),
        ignore: [find.text('Below')],
      ),
      isEmpty,
    );
  });

  testWidgets('a spinner that never stops does not hang it', (tester) async {
    final findings = await tapGo(
      tester,
      const Column(
        children: [
          _Spinner(),
          _Switch(before: SizedBox(), after: SizedBox(height: 50)),
        ],
      ),
    );
    expect(findings.single.kind, LayoutFindingKind.jump);
  });

  testWidgets('a button and its own words are one thing', (tester) async {
    final findings = await tapGo(
      tester,
      _Switch(
        before: const SizedBox(),
        after: const SizedBox(height: 50),
        last: TestButton(onPressed: () {}, child: const Text('Next')),
      ),
      ignore: [find.text('Below'), find.text('Further below')],
    );
    expect(findings.single.element, 'button "Next"');
    expect(findings.single.alsoMoved, 0);
  });

  testWidgets('sees inside a page that is tappable as a whole', (tester) async {
    final findings = await tapGo(
      tester,
      GestureDetector(
        onTap: () {},
        child: const _Switch(before: SizedBox(), after: SizedBox(height: 50)),
      ),
    );
    expect(findings.single.kind, LayoutFindingKind.jump);
  });

  testWidgets('a swap for a copy somewhere else is a handOff', (tester) async {
    final findings = await tapGo(
      tester,
      const _Switch(
        before: SizedBox(
          key: ValueKey(1),
          height: 80,
          child: Align(alignment: Alignment.topLeft, child: Text('Same')),
        ),
        after: Padding(
          key: ValueKey(2),
          padding: EdgeInsets.only(top: 40),
          child: SizedBox(
            height: 40,
            child: Align(alignment: Alignment.topLeft, child: Text('Same')),
          ),
        ),
      ),
    );
    expect(findings.single.kind, LayoutFindingKind.handOff);
    expect(findings.single.distanceDp, 40);
  });

  testWidgets('the same words appearing twice is not a swap', (tester) async {
    final findings = await tapGo(
      tester,
      const _Switch(
        before: SizedBox(height: 50),
        after: SizedBox(height: 50, child: Text('Below')),
      ),
    );
    expect(findings, isEmpty);
  });

  for (final curve in [
    Curves.easeOutExpo,
    Curves.easeOutCirc,
    Curves.fastLinearToSlowEaseIn,
    Curves.easeInOutCubicEmphasized,
  ]) {
    testWidgets('a fast start passes: $curve', (tester) async {
      expect(await tapGo(tester, _Slide(curve)), isEmpty);
    });
  }

  testWidgets('expectHoldsStill says what moved, in words', (tester) async {
    await tester.pumpWidget(
      const TestApp(
        home: _Switch(before: SizedBox(), after: SizedBox(height: 50)),
      ),
    );
    String? message;
    try {
      await expectHoldsStill(tester, () => tester.tap(find.text('Go')));
    } on TestFailure catch (e) {
      message = e.message;
    }
    expect(
      message,
      'Something moved that should have held still:\n'
      '  text "Below" jumped 50 px down in one frame. '
      '1 more moved with it\n'
      '  █▁▁▁▁▁▁▁▁▁▁▁',
    );
  });

  testWidgets('a glide is drawn as a slope', (tester) async {
    await tester.pumpWidget(const TestApp(home: _Slide(Curves.linear)));
    final recorder = LayoutRecorder({
      'below': find.text('Below'),
    }, lateThresholdMs: 0);
    await recorder.record(tester, '', () => tester.tap(find.text('Go')));
    expect(recorder.findings.first.path, matches(r'^█+▇+▆+▅+▄+▃+▂+▁+$'));
  });

  testWidgets('something that only grew has not moved', (tester) async {
    final findings = await tapGo(
      tester,
      const Align(alignment: Alignment.topLeft, child: _Counter()),
    );
    expect(findings, isEmpty);
  });

  testWidgets('a thing that turns on the spot has not moved', (tester) async {
    await tester.pumpWidget(const TestApp(home: _Turn()));
    final recorder = LayoutRecorder.everything();
    await recorder.record(tester, '', () => tester.tap(find.text('Go')));
    expect(recorder.findings, isEmpty);
  });

  testWidgets('and has not moved when it is watched by name', (tester) async {
    await tester.pumpWidget(const TestApp(home: _Turn()));
    final recorder = LayoutRecorder({'arrow': find.text('A long arrow')});
    await recorder.record(tester, '', () => tester.tap(find.text('Go')));
    expect(recorder.findings, isEmpty);
  });

  testWidgets('an icon that goes and one that comes are two icons', (
    tester,
  ) async {
    Widget icon(Alignment alignment) => SizedBox(
      key: ValueKey(alignment),
      height: 40,
      child: Align(alignment: alignment, child: const Icon(IconData(0xe156))),
    );
    final findings = await tapGo(
      tester,
      _Switch(before: icon(Alignment.topLeft), after: icon(Alignment.topRight)),
    );
    expect(findings, isEmpty);
  });

  testWidgets('names the thing with words, not the icon beside it', (
    tester,
  ) async {
    var on = false;
    final findings = await tapGo(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TestButton(
              onPressed: () => setState(() => on = true),
              child: const Text('Go'),
            ),
            Row(
              children: [
                SizedBox(width: on ? 30 : 0),
                const Text('Label'),
                SizedBox(width: on ? 20 : 0),
                const Icon(IconData(0xe156)),
              ],
            ),
          ],
        ),
      ),
    );
    expect(findings.single.element, 'text "Label"');
    expect(findings.single.alsoMoved, 1);
  });

  testWidgets('a small move of some words does not hide a big one', (
    tester,
  ) async {
    var on = false;
    final findings = await tapGo(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Row(
          children: [
            TestButton(
              onPressed: () => setState(() => on = true),
              child: const Text('Go'),
            ),
            SizedBox(width: on ? 2 : 0),
            const Text('Label'),
            SizedBox(width: on ? 100 : 0),
            const Icon(IconData(0xe156)),
          ],
        ),
      ),
    );
    expect(findings.single.element, 'icon');
    expect(findings.single.edges.far, 102);
  });

  testWidgets('jumping away and back later is a jump', (tester) async {
    var room = 0.0;
    final findings = await tapGo(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            TestButton(
              onPressed: () {
                setState(() => room = 60);
                Timer(
                  const Duration(milliseconds: 100),
                  () => setState(() => room = 0),
                );
              },
              child: const Text('Go'),
            ),
            SizedBox(height: room),
            const Text('Below'),
          ],
        ),
      ),
    );
    expect(findings.first.kind, LayoutFindingKind.jump);
    expect(
      findings.map((f) => f.kind),
      isNot(contains(LayoutFindingKind.wobble)),
    );
  });

  testWidgets('a jump counts even if the thing is gone a moment later', (
    tester,
  ) async {
    var room = 0.0;
    var there = true;
    final findings = await tapGo(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            TestButton(
              onPressed: () {
                setState(() => room = 60);
                Timer(
                  const Duration(milliseconds: 16),
                  () => setState(() => there = false),
                );
              },
              child: const Text('Go'),
            ),
            SizedBox(height: room),
            if (there) const Text('Below'),
          ],
        ),
      ),
    );
    expect(findings.single.kind, LayoutFindingKind.jump);
    expect(findings.single.element, 'text "Below"');
  });

  testWidgets('something cut off by what is around it is not judged', (
    tester,
  ) async {
    final findings = await tapGo(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          height: 40,
          child: PhysicalModel(
            color: Color(0xFFFFFFFF),
            clipBehavior: Clip.hardEdge,
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minHeight: 0,
              maxHeight: 400,
              child: _Switch(
                before: SizedBox(height: 100),
                after: SizedBox(height: 160),
              ),
            ),
          ),
        ),
      ),
    );
    expect(findings, isEmpty);
  });

  testWidgets('says how many frames it took, and both ways it went', (
    tester,
  ) async {
    const jump = LayoutFinding(
      action: '',
      element: 'text "Below"',
      kind: LayoutFindingKind.jump,
      distanceDp: 76,
      durationMs: 32,
      atMs: 0,
      edges: EdgeDeltas(left: 76, right: 76, top: 40, bottom: 40),
    );
    expect(
      '$jump',
      'text "Below" jumped 76 px right and 40 px down in two frames',
    );
  });

  testWidgets('a button made without GestureDetector counts too', (
    tester,
  ) async {
    final findings = await tapGo(
      tester,
      _Switch(
        before: const SizedBox(),
        after: const SizedBox(height: 50),
        last: RawGestureDetector(
          gestures: {
            TapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  TapGestureRecognizer.new,
                  (tap) => tap.onTap = () {},
                ),
          },
          child: const SizedBox.square(dimension: 20),
        ),
      ),
      ignore: [find.text('Below'), find.text('Further below')],
    );
    expect(findings.single.element, 'button');
  });

  testWidgets('what is offstage is not judged', (tester) async {
    var on = false;
    final findings = await tapGo(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            TestButton(
              onPressed: () => setState(() => on = true),
              child: const Text('Go'),
            ),
            Offstage(
              child: Column(
                children: [
                  SizedBox(height: on ? 50 : 0),
                  const Text('Hidden'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    expect(findings, isEmpty);
  });

  testWidgets('one that fades out before a copy fades in is no swap', (
    tester,
  ) async {
    final findings = await tapGo(tester, const _FadeAcross());
    expect(
      findings.map((f) => f.kind),
      isNot(contains(LayoutFindingKind.handOff)),
    );
  });

  testWidgets('a text field goes by its own name', (tester) async {
    final field = TextEditingController(text: 'Ada');
    final focus = FocusNode();
    addTearDown(field.dispose);
    addTearDown(focus.dispose);
    final builder = TextSelectionGestureDetectorBuilder(
      delegate: _Field(GlobalKey<EditableTextState>()),
    );
    final findings = await tapGo(
      tester,
      MediaQuery(
        data: const MediaQueryData(),
        child: _Switch(
          before: const SizedBox(),
          after: const SizedBox(height: 50),
          last: builder.buildGestureDetector(
            child: const SizedBox(height: 20, child: Text('Name')),
          ),
        ),
      ),
      ignore: [find.text('Below'), find.text('Further below')],
    );
    expect(findings.single.element, 'text field "Name"');
  });

  testWidgets('rows of a list that was dragged may move', (tester) async {
    await tester.pumpWidget(
      TestApp(
        home: ListView(
          children: [
            for (var i = 0; i < 40; i++)
              SizedBox(height: 50, child: Text('Row $i')),
          ],
        ),
      ),
    );
    final recorder = LayoutRecorder.everything();
    await recorder.record(
      tester,
      '',
      () => tester.drag(find.byType(ListView), const Offset(0, -120)),
    );
    expect(tester.getTopLeft(find.text('Row 4')).dy, lessThan(200));
    expect(recorder.findings, isEmpty);
  });
}

class _Turn extends StatefulWidget {
  const _Turn();

  @override
  State<_Turn> createState() => _TurnState();
}

class _TurnState extends State<_Turn> {
  double _turns = 0;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TestButton(
        onPressed: () => setState(() => _turns = 0.5),
        child: const Text('Go'),
      ),
      AnimatedRotation(
        turns: _turns,
        duration: const Duration(milliseconds: 200),
        child: const Text('A long arrow'),
      ),
    ],
  );
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 9;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TestButton(
        onPressed: () => setState(() => _count++),
        child: const Text('Go'),
      ),
      Text('$_count'),
    ],
  );
}

class _Field implements TextSelectionGestureDetectorBuilderDelegate {
  _Field(this.editableTextKey);

  @override
  final GlobalKey<EditableTextState> editableTextKey;

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;
}

/// Fades some text out, and then in again further down.
class _FadeAcross extends StatefulWidget {
  const _FadeAcross();

  @override
  State<_FadeAcross> createState() => _FadeAcrossState();
}

class _FadeAcrossState extends State<_FadeAcross>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TestButton(onPressed: _fade.forward, child: const Text('Go')),
      AnimatedBuilder(
        animation: _fade,
        builder: (context, _) {
          final t = _fade.value;
          return Padding(
            key: ValueKey(t < 0.5),
            padding: EdgeInsets.only(top: t < 0.5 ? 0 : 80),
            child: Opacity(
              opacity: t < 0.5 ? 1 - 1.8 * t : (2 * t - 0.9).clamp(0, 1),
              child: const Text('Same'),
            ),
          );
        },
      ),
    ],
  );
}
