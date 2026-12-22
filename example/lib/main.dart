import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart' show LiveWidgetController;
import 'package:hold_still/hold_still.dart';

import 'answer_card.dart';
import 'look.dart';
import 'trace.dart';

void main() => runApp(
  WidgetsApp(
    title: 'hold_still',
    color: Look.paper,
    debugShowCheckedModeBanner: false,
    builder: (context, _) => const Demo(),
  ),
);

/// One card, three ways. Press Check on any of them and hold_still says
/// whether anything jumped.
class Demo extends StatelessWidget {
  const Demo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Look.paper,
    child: Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 30,
          runSpacing: 34,
          children: [
            Trial(
              room: Room.none,
              title: 'No room',
              color: Look.rose,
              startAfter: 900,
            ),
            Trial(
              room: Room.held,
              title: 'Room held',
              color: Look.blue,
              startAfter: 2900,
            ),
            Trial(
              room: Room.glides,
              title: 'Glides',
              color: Look.violet,
              startAfter: 4900,
            ),
          ],
        ),
      ),
    ),
  );
}

/// A card, the path its Next button took, and what hold_still found.
class Trial extends StatefulWidget {
  const Trial({
    required this.room,
    required this.title,
    required this.color,
    required this.startAfter,
    super.key,
  });

  final Room room;
  final String title;
  final Color color;

  /// Milliseconds until it presses Check for you, once.
  final int startAfter;

  @override
  State<Trial> createState() => _TrialState();
}

class _TrialState extends State<Trial> with SingleTickerProviderStateMixin {
  static const _span = 700;

  final _next = GlobalKey();
  final _points = <(int, double)>[];
  late final Ticker _ticker = createTicker(_sample);
  bool _checked = false;
  bool _busy = false;
  double _start = 0;
  List<LayoutFinding>? _findings;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.startAfter), _check);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  double get _top => (_next.currentContext!.findRenderObject()! as RenderBox)
      .localToGlobal(Offset.zero)
      .dy;

  void _sample(Duration t) {
    if (t.inMilliseconds > _span) return _ticker.stop();
    setState(() => _points.add((t.inMilliseconds, _top - _start)));
  }

  Future<void> _check() async {
    if (_busy || !mounted) return;
    _busy = true;
    final live = LiveWidgetController(WidgetsBinding.instance);
    if (_checked) {
      setState(() {
        _checked = false;
        _findings = null;
        _points.clear();
      });
      await live.pump(const Duration(milliseconds: 500));
      if (!mounted) return;
    }
    _start = _top;
    // Draws a little of the path before anything happens.
    await _ticker.start().orCancel.timeout(
      const Duration(milliseconds: 120),
      onTimeout: () {},
    );
    final recorder = LayoutRecorder.everything();
    final findings = await recorder.record(
      live,
      '',
      () async => setState(() => _checked = true),
      maxDuration: const Duration(milliseconds: 800),
    );
    if (mounted) setState(() => _findings = findings);
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final findings = _findings;
    final moved = _points.isEmpty ? 0 : _points.last.$2.round();
    final (verdict, ground, line) = switch (findings) {
      null => ('', Look.card, Look.soft),
      [] when moved == 0 => ('Passes. It held still', Look.green, Look.right),
      [] => ('Passes. It moved smoothly', Look.green, Look.right),
      _ => ('Fails. Jumped $moved px in one frame', Look.rose, Look.wrong),
    };
    return SizedBox(
      width: 300,
      child: Box(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Strip(color: widget.color, text: widget.title, below: true),
            Container(
              constraints: const BoxConstraints(minHeight: 262),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: AnswerCard(
                room: widget.room,
                checked: _checked,
                nextKey: _next,
                onCheck: _check,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: CustomPaint(
                size: const Size(double.infinity, 48),
                painter: TracePainter(_points, color: line, span: _span),
              ),
            ),
            _Strip(color: ground, text: verdict, below: false),
          ],
        ),
      ),
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required this.color, required this.text, required this.below});

  final Color color;
  final String text;

  /// Whether what it belongs to is below it.
  final bool below;

  @override
  Widget build(BuildContext context) {
    const edge = BorderSide(width: 2);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 7, 12, 8),
      decoration: BoxDecoration(
        color: color,
        border: below ? const Border(bottom: edge) : const Border(top: edge),
      ),
      child: Text(text, style: Look.text(17)),
    );
  }
}
