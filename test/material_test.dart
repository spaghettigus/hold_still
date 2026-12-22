// What hold_still makes of Flutter's own widgets.
//
// Flutter is moving these to the material_ui package. Until every version
// tested here has that, they come from Flutter itself.
// ignore_for_file: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hold_still/hold_still.dart';

typedef _Build = Widget Function(BuildContext, int, void Function(int));

class _Set extends StatefulWidget {
  const _Set(this.b);

  final _Build b;

  @override
  State<_Set> createState() => _SetState();
}

class _SetState extends State<_Set> {
  int n = 0;

  @override
  Widget build(BuildContext c) => widget.b(c, n, (v) => setState(() => n = v));
}

Widget app(Widget home) => MaterialApp(home: Scaffold(body: home));

/// These move their labels when the check mark comes and goes.
const _moves = {'segmented button', 'filter chip'};

void main() {
  void probe(
    String name,
    Widget Function() page,
    Future<void> Function(WidgetTester) act,
  ) {
    testWidgets(name, (tester) async {
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      final recorder = LayoutRecorder.everything();
      await recorder.record(tester, '', () => act(tester));
      expect(recorder.findings, _moves.contains(name) ? isNotEmpty : isEmpty);
    });
  }

  Future<void> Function(WidgetTester) tap(Object what) =>
      (tester) => tester.tap(
        what is IconData ? find.byIcon(what) : find.text('$what').last,
      );

  probe(
    'filled button',
    () => app(FilledButton(onPressed: () {}, child: const Text('Go'))),
    tap('Go'),
  );
  probe(
    'floating button',
    () => MaterialApp(
      home: Scaffold(
        floatingActionButton: FloatingActionButton(
          onPressed: () {},
          child: const Icon(Icons.add),
        ),
        body: const Text('Body'),
      ),
    ),
    tap(Icons.add),
  );
  probe(
    'switch',
    () => app(
      _Set(
        (c, n, set) => SwitchListTile(
          value: n == 1,
          onChanged: (v) => set(v ? 1 : 0),
          title: const Text('Wifi'),
        ),
      ),
    ),
    tap('Wifi'),
  );
  probe(
    'checkbox',
    () => app(
      _Set(
        (c, n, set) => CheckboxListTile(
          value: n == 1,
          onChanged: (v) => set(1),
          title: const Text('Agree'),
        ),
      ),
    ),
    tap('Agree'),
  );
  probe(
    'segmented button',
    () => app(
      _Set(
        (c, n, set) => SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Day')),
            ButtonSegment(value: 1, label: Text('Week')),
          ],
          selected: {n},
          onSelectionChanged: (s) => set(s.first),
        ),
      ),
    ),
    tap('Week'),
  );
  probe(
    'filter chip',
    () => app(
      _Set(
        (c, n, set) => Wrap(
          children: [
            for (var i = 0; i < 3; i++)
              FilterChip(
                label: Text('Chip $i'),
                selected: n == i,
                onSelected: (_) => set(i),
              ),
          ],
        ),
      ),
    ),
    tap('Chip 1'),
  );
  probe(
    'expansion tile',
    () => app(
      const Column(
        children: [
          ExpansionTile(
            title: Text('More'),
            children: [ListTile(title: Text('Inside'))],
          ),
          Text('Below'),
        ],
      ),
    ),
    tap('More'),
  );
  probe(
    'dialog',
    () => app(
      Builder(
        builder: (c) => FilledButton(
          onPressed: () => showDialog<void>(
            context: c,
            builder: (_) => const AlertDialog(title: Text('Sure?')),
          ),
          child: const Text('Ask'),
        ),
      ),
    ),
    tap('Ask'),
  );
  probe(
    'bottom sheet',
    () => app(
      Builder(
        builder: (c) => FilledButton(
          onPressed: () => showModalBottomSheet<void>(
            context: c,
            builder: (_) => const Text('Sheet'),
          ),
          child: const Text('Open'),
        ),
      ),
    ),
    tap('Open'),
  );
  probe(
    'snack bar under a floating button',
    () => MaterialApp(
      home: Scaffold(
        floatingActionButton: FloatingActionButton(
          onPressed: () {},
          child: const Icon(Icons.add),
        ),
        body: Builder(
          builder: (c) => FilledButton(
            onPressed: () =>
                ScaffoldMessenger.of(c)
                    .showSnackBar(const SnackBar(content: Text('Saved'))),
            child: const Text('Save'),
          ),
        ),
      ),
    ),
    tap('Save'),
  );
  probe(
    'push an iPhone page',
    () => MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => FilledButton(
            onPressed: () => Navigator.of(c).push(
              CupertinoPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Page 2')),
              ),
            ),
            child: const Text('Go'),
          ),
        ),
      ),
    ),
    tap('Go'),
  );
  probe(
    'push a page',
    () => app(
      Builder(
        builder: (c) => FilledButton(
          onPressed: () => Navigator.of(c).push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Two')),
                body: const Text('Page two'),
              ),
            ),
          ),
          child: const Text('Open'),
        ),
      ),
    ),
    tap('Open'),
  );
  probe(
    'popup menu',
    () => app(
      PopupMenuButton<int>(
        itemBuilder: (_) => const [
          PopupMenuItem(value: 1, child: Text('Edit')),
        ],
      ),
    ),
    tap(Icons.more_vert),
  );
  probe(
    'dropdown',
    () => app(
      _Set(
        (c, n, set) => DropdownButton<int>(
          value: n,
          items: const [
            DropdownMenuItem(value: 0, child: Text('One')),
            DropdownMenuItem(value: 1, child: Text('Two')),
          ],
          onChanged: (v) => set(v!),
        ),
      ),
    ),
    tap('One'),
  );
  probe(
    'drawer',
    () => MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('App')),
        drawer: const Drawer(child: Text('Menu')),
        body: const Text('Body'),
      ),
    ),
    tap(Icons.menu),
  );
  probe(
    'tabs',
    () => MaterialApp(
      home: DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            bottom: const TabBar(
              tabs: [
                Tab(text: 'A'),
                Tab(text: 'B'),
              ],
            ),
          ),
          body: const TabBarView(children: [Text('First'), Text('Second')]),
        ),
      ),
    ),
    tap('B'),
  );
  probe(
    'navigation bar',
    () => MaterialApp(
      home: _Set(
        (c, n, set) => Scaffold(
          body: Text('Page $n'),
          bottomNavigationBar: NavigationBar(
            selectedIndex: n,
            onDestinationSelected: set,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
            ],
          ),
        ),
      ),
    ),
    tap('Search'),
  );
  probe(
    'bottom navigation bar',
    () => MaterialApp(
      home: _Set(
        (c, n, set) => Scaffold(
          body: Text('Page $n'),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: n,
            onTap: set,
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
              BottomNavigationBarItem(
                icon: Icon(Icons.search),
                label: 'Search',
              ),
            ],
          ),
        ),
      ),
    ),
    tap('Search'),
  );
  probe(
    'stepper',
    () => app(
      _Set(
        (c, n, set) => Stepper(
          currentStep: n,
          onStepContinue: () => set(1),
          steps: const [
            Step(title: Text('One'), content: Text('First')),
            Step(title: Text('Two'), content: Text('Second')),
          ],
        ),
      ),
    ),
    (t) => t.tap(find.text('Continue').first),
  );
  const field = Column(
    children: [
      TextField(decoration: InputDecoration(labelText: 'Name')),
      Text('Below'),
    ],
  );
  probe(
    'focus a text field',
    () => app(field),
    (t) => t.tap(find.byType(TextField)),
  );
  probe(
    'type in a text field',
    () => app(field),
    (t) => t.enterText(find.byType(TextField), 'Ada'),
  );
  probe(
    'scroll by dragging',
    () => app(
      ListView(
        children: [
          for (var i = 0; i < 40; i++) ListTile(title: Text('Row $i')),
        ],
      ),
    ),
    (t) => t.drag(find.byType(ListView), const Offset(0, -200)),
  );
  probe(
    'animated switcher',
    () => app(
      _Set(
        (c, n, set) => Column(
          children: [
            FilledButton(onPressed: () => set(1), child: const Text('Go')),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: Text('Value $n', key: ValueKey(n)),
            ),
          ],
        ),
      ),
    ),
    tap('Go'),
  );
}
