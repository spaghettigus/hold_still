import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hold_still/hold_still.dart';

import '../support/test_app.dart';
import 'flutter_test_config.dart';

/// Opens [room] above some text, at once or over 200 ms.
class _Opens extends StatefulWidget {
  const _Opens({this.room = 50, this.glide = false});

  final double room;
  final bool glide;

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
          onPressed: () => setState(() => _open = true),
          child: const Text('Go'),
        ),
        AnimatedContainer(
          duration: Duration(milliseconds: widget.glide ? 200 : 0),
          height: _open ? widget.room : 0,
        ),
        const Text('Below'),
      ],
    ),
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
    ]) {
      test('nothing in "$quiet"', () => expect(found[quiet], isEmpty));
    }

    test('a listed jump that got bigger', () {
      expect(found['a jump that got bigger'], hasLength(1));
    });
  });
}
