import 'package:example/answer_card.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hold_still/hold_still.dart';

class _Page extends StatefulWidget {
  const _Page(this.room);

  final Room room;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  bool _checked = false;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topCenter,
      child: AnswerCard(
        room: widget.room,
        checked: _checked,
        onCheck: () => setState(() => _checked = true),
      ),
    ),
  );
}

void main() {
  for (final room in [Room.held, Room.glides]) {
    testWidgets('nothing jumps when the answer is checked: $room', (
      tester,
    ) async {
      await tester.pumpWidget(_Page(room));
      await expectHoldsStill(tester, () => tester.tap(find.text('Check')));
    });
  }

  // See what a failure says:
  //   flutter test --run-skipped --name "no room"
  testWidgets('no room', skip: true, (tester) async {
    await tester.pumpWidget(const _Page(Room.none));
    await expectHoldsStill(tester, () => tester.tap(find.text('Check')));
  });

  testWidgets('a card with no room is caught', (tester) async {
    await tester.pumpWidget(const _Page(Room.none));
    final recorder = LayoutRecorder.everything();
    await recorder.record(
      tester,
      'check',
      () => tester.tap(find.text('Check')),
    );
    expect(recorder.findings.single.kind, LayoutFindingKind.jump);
    expect(recorder.findings.single.distanceDp, 60);
  });
}
