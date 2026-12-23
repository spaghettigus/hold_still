import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hold_still/hold_still.dart';

import '../support/test_app.dart';
import 'flutter_test_config.dart';

/// Opens [room] above some text, at once or over 200 ms.
class _Opens extends StatefulWidget {
  const _Opens({
    this.room = 50,
    this.glide = false,
    this.after = Duration.zero,
    this.busy = false,
  });

  final double room;
  final bool glide;

  /// How long after the tap it opens.
  final Duration after;

  /// Whether something that never ends is animating beside it.
  final bool busy;

  @override
  State<_Opens> createState() => _OpensState();
}

class _OpensState extends State<_Opens> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => TestApp(
    home: Column(
      children: [
        TestButton(
          onPressed: () => widget.after == Duration.zero
              ? setState(() => _open = true)
              : Timer(widget.after, () => setState(() => _open = true)),
          child: const Text('Go'),
        ),
        if (widget.busy) const _Busy(),
        AnimatedContainer(
          duration: Duration(milliseconds: widget.glide ? 200 : 0),
          height: _open ? widget.room : 0,
        ),
        const Text('Below'),
      ],
    ),
  );
}

class _Busy extends StatefulWidget {
  const _Busy();

  @override
  State<_Busy> createState() => _BusyState();
}

class _BusyState extends State<_Busy> with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turns,
    child: const SizedBox.square(dimension: 9),
  );
}

// These are ordinary tests. Not one of them mentions hold_still. The last
// group reads what it made of them.
void main() {
  testWidgets('a jump', (tester) async {
    await tester.pumpWidget(const _Opens());
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
  });

  testWidgets('a glide, though the test skips its frames', (tester) async {
    await tester.pumpWidget(const _Opens(glide: true));
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a small jump', (tester) async {
    await tester.pumpWidget(const _Opens(room: 3));
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
  });

  testWidgets('a jump that is listed', (tester) async {
    await tester.pumpWidget(const _Opens());
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
  });

  testWidgets('a jump that got bigger', (tester) async {
    await tester.pumpWidget(const _Opens());
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
  });

  testWidgets('skipped by name', (tester) async {
    await tester.pumpWidget(const _Opens());
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
  });

  testWidgets('the test shows something else', (tester) async {
    await tester.pumpWidget(const _Opens(room: 0));
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pumpWidget(const _Opens(room: 90));
  });

  testWidgets('a glide in uneven frames', (tester) async {
    await tester.pumpWidget(const _Opens(room: 200, glide: true));
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 193));
    await tester.pumpAndSettle();
  });

  testWidgets('a shake', (tester) async {
    var on = false;
    await tester.pumpWidget(
      TestApp(
        home: StatefulBuilder(
          builder: (context, setState) => TweenAnimationBuilder(
            tween: Tween<double>(begin: 0, end: on ? 1 : 0),
            duration: const Duration(milliseconds: 400),
            builder: (context, t, child) => Transform.translate(
              offset: Offset(8 * (1 - t) * math.sin(t * 6 * math.pi), 0),
              child: child,
            ),
            child: TestButton(
              onPressed: () => setState(() => on = true),
              child: const Text('Go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
  });

  testWidgets('a test that ends halfway through a glide', (tester) async {
    await tester.pumpWidget(const _Opens(room: 200, glide: true));
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 33));
  });

  testWidgets('a jump in the last frame of a test', (tester) async {
    await tester.pumpWidget(const _Opens());
    await tester.tap(find.text('Go'));
    await tester.pump();
  });

  testWidgets('a jump away and back', (tester) async {
    var room = 0.0;
    await tester.pumpWidget(
      TestApp(
        home: StatefulBuilder(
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
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('a jump, then a frame out of step', (tester) async {
    await tester.pumpWidget(const _Opens(after: Duration(milliseconds: 5)));
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 5));
  });

  testWidgets('a tap that is checked closely', (tester) async {
    await tester.pumpWidget(const _Opens());
    await expectHoldsStill(
      tester,
      () => tester.tap(find.text('Go')),
      ignore: [find.text('Below')],
    );
  });

  testWidgets('a drag', (tester) async {
    var top = 0.0;
    await tester.pumpWidget(
      TestApp(
        home: StatefulBuilder(
          builder: (context, setState) => Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: EdgeInsets.only(top: top),
              child: GestureDetector(
                onTap: () {},
                onVerticalDragUpdate: (d) =>
                    setState(() => top += d.delta.dy.abs()),
                child: const Text('Handle'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.text('Handle'), const Offset(0, 90));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Handle')).dy, greaterThan(20));
  });

  testWidgets('a jump long after the tap', (tester) async {
    await tester.pumpWidget(
      const _Opens(after: Duration(seconds: 3), busy: true),
    );
    await tester.tap(find.text('Go'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });

  testWidgets('a jump long after the tap, on a still page', (tester) async {
    await tester.pumpWidget(const _Opens(after: Duration(seconds: 3)));
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('an animation is where it would be anyway', (tester) async {
    await tester.pumpWidget(const _Opens(room: 200, glide: true));
    await tester.tap(find.text('Go'));
    final start = tester.getTopLeft(find.text('Below')).dy;
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(find.text('Below')).dy, start);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(find.text('Below')).dy, start + 100);
  });

  final looks = ValueVariant({'light', 'dark'});
  testWidgets('skipped in every look', variant: looks, (tester) async {
    await tester.pumpWidget(const _Opens());
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
  });

  testWidgets('a menu that opens and scrolls', (tester) async {
    final scroll = ScrollController();
    var open = false;
    await tester.pumpWidget(
      TestApp(
        home: StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              TestButton(
                onPressed: () => setState(() => open = true),
                child: const Text('Row 1'),
              ),
              if (open)
                Expanded(
                  child: ListView(
                    controller: scroll,
                    children: [
                      for (var i = 0; i < 40; i++)
                        SizedBox(height: 50, child: Text('Row $i')),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Row 1'));
    await tester.pump();
    scroll.jumpTo(30);
    await tester.pumpAndSettle();
  });

  group('what it found', () {
    test('in a test that jumps', () {
      final jump = found['a jump']!.single;
      expect(jump.element, 'text "Below"');
      expect(jump.kind, LayoutFindingKind.jump);
      expect(jump.edges.shift, const Offset(0, 50));
    });

    for (final quiet in [
      'a glide, though the test skips its frames',
      'a small jump',
      'a jump that is listed',
      'skipped by name',
      'the test shows something else',
      'a glide in uneven frames',
      'a shake',
      'a menu that opens and scrolls',
      'a test that ends halfway through a glide',
      'a tap that is checked closely',
      'a drag',
      'a jump long after the tap',
      'a jump long after the tap, on a still page',
      'an animation is where it would be anyway',
      'skipped in every look (variant: light)',
      'skipped in every look (variant: dark)',
    ]) {
      test('nothing in "$quiet"', () => expect(found[quiet], isEmpty));
    }

    for (final loud in [
      'a jump in the last frame of a test',
      'a jump, then a frame out of step',
      'a jump away and back',
    ]) {
      test('one in "$loud"', () => expect(found[loud], hasLength(1)));
    }

    test('a listed jump that got bigger', () {
      expect(found['a jump that got bigger'], hasLength(1));
    });
  });
}
