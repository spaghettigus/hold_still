// Every jump and fix in doc/common-jumps.md, run.
//
// Flutter is moving these widgets to the material_ui package. Until every
// version tested here has that, they come from Flutter itself.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hold_still/hold_still.dart';

typedef Build = Widget Function(bool tapped, VoidCallback tap);

/// Builds a page before and after a tap.
class _Page extends StatefulWidget {
  const _Page(this.build);

  final Build build;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  bool _tapped = false;

  @override
  Widget build(BuildContext context) =>
      widget.build(_tapped, () => setState(() => _tapped = true));
}

Widget _form({String? helperText}) {
  final form = GlobalKey<FormState>();
  Widget field(String label) => TextFormField(
    decoration: InputDecoration(labelText: label, helperText: helperText),
    validator: (_) => 'Enter your ${label.toLowerCase()}',
  );
  return Form(
    key: form,
    child: Column(
      children: [
        field('Email'),
        field('Password'),
        FilledButton(
          onPressed: () => form.currentState!.validate(),
          child: const Text('Sign in'),
        ),
      ],
    ),
  );
}

const _spinner = SizedBox.square(
  dimension: 20,
  child: CircularProgressIndicator(),
);

Widget _counter(Widget Function(Widget number) around) => _Page(
  (tapped, tap) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      TextButton(onPressed: () {}, child: const Text('Less')),
      around(Text(tapped ? '10' : '9')),
      TextButton(onPressed: tap, child: const Text('More')),
    ],
  ),
);

Widget _chips({required bool checkmark}) => _Page(
  (tapped, tap) => Wrap(
    children: [
      for (final (label, picked) in [('Vegan', !tapped), ('Quick', tapped)])
        FilterChip(
          label: Text(label),
          selected: picked,
          showCheckmark: checkmark,
          onSelected: (_) => tap(),
        ),
    ],
  ),
);

Widget _segments({required bool icon}) => _Page(
  (tapped, tap) => Align(
    alignment: Alignment.topLeft,
    child: SegmentedButton(
      showSelectedIcon: icon,
      segments: const [
        ButtonSegment(value: false, label: Text('Day')),
        ButtonSegment(value: true, label: Text('Week')),
      ],
      selected: {tapped},
      onSelectionChanged: (_) => tap(),
    ),
  ),
);

void main() {
  final cases = <String, ({String tap, Widget jumps, Widget holds})>{
    'form errors push the form down': (
      tap: 'Sign in',
      jumps: _form(),
      holds: _form(helperText: ' '),
    ),
    'a button turns into a spinner': (
      tap: 'Pay',
      jumps: _Page(
        (tapped, tap) => Column(
          children: [
            if (tapped)
              _spinner
            else
              FilledButton(onPressed: tap, child: const Text('Pay')),
            TextButton(onPressed: () {}, child: const Text('Cancel')),
          ],
        ),
      ),
      holds: _Page(
        (tapped, tap) => Column(
          children: [
            FilledButton(
              onPressed: tapped ? null : tap,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Visibility.maintain(
                    visible: !tapped,
                    child: const Text('Pay'),
                  ),
                  if (tapped) _spinner,
                ],
              ),
            ),
            TextButton(onPressed: () {}, child: const Text('Cancel')),
          ],
        ),
      ),
    ),
    'a message shows up above': (
      tap: 'Send',
      jumps: _Page(
        (tapped, tap) => Column(
          children: [
            if (tapped) const Text('You are offline'),
            FilledButton(onPressed: tap, child: const Text('Send')),
          ],
        ),
      ),
      holds: _Page(
        (tapped, tap) => Column(
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: tapped ? const Text('You are offline') : const SizedBox(),
            ),
            FilledButton(onPressed: tap, child: const Text('Send')),
          ],
        ),
      ),
    ),
    'a number gets wider': (
      tap: 'More',
      jumps: _counter((number) => number),
      holds: _counter(
        (number) => SizedBox(width: 48, child: Center(child: number)),
      ),
    ),
    'the check mark moves to another filter chip': (
      tap: 'Quick',
      jumps: _chips(checkmark: true),
      holds: _chips(checkmark: false),
    ),
    'the check mark moves to another segment': (
      tap: 'Week',
      jumps: _segments(icon: true),
      holds: _segments(icon: false),
    ),
  };

  for (final MapEntry(key: name, value: page) in cases.entries) {
    Future<List<LayoutFinding>> check(WidgetTester tester, Widget body) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: body)));
      final recorder = LayoutRecorder.everything();
      return recorder.record(tester, '', () => tester.tap(find.text(page.tap)));
    }

    testWidgets(name, (tester) async {
      final findings = await check(tester, page.jumps);
      expect(findings, isNotEmpty);
    });

    testWidgets('$name: fixed', (tester) async {
      expect(await check(tester, page.holds), isEmpty);
    });
  }

  testWidgets('the login form drops its button 40 px', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: _form())));
    final recorder = LayoutRecorder.everything();
    await recorder.record(tester, '', () => tester.tap(find.text('Sign in')));
    expect(
      recorder.findings.single.toString(),
      'button "Sign in" jumped 40 px down in one frame. '
      '2 more moved with it',
    );
  });
}
