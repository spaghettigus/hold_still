import 'package:flutter/widgets.dart';

/// The demo's colors, and the two boxes everything is made of.
abstract final class Look {
  static const paper = Color(0xFFFDF6EB);
  static const card = Color(0xFFFEFBF7);
  static const shade = Color(0xFFC2A67A);
  static const ink = Color(0xFF000000);
  static const soft = Color(0xFF4D4D4D);
  static const rose = Color(0xFFFDC5D3);
  static const gold = Color(0xFFFCE2BC);
  static const blue = Color(0xFFB4D2FF);
  static const violet = Color(0xFFCCB1F3);
  static const green = Color(0xFFBCE6BE);
  static const wrong = Color(0xFFB3203F);
  static const right = Color(0xFF2C6E30);

  static TextStyle text(double size, {Color color = ink}) => TextStyle(
    fontFamily: 'Averia Serif Libre',
    color: color,
    fontSize: size,
    height: 1.3,
  );
}

/// An outlined box with a hard shadow.
class Box extends StatelessWidget {
  const Box({
    required this.child,
    this.color = Look.card,
    this.shadow = 6,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final Widget child;
  final Color color;
  final double shadow;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      border: Border.all(width: 2),
      boxShadow: [
        if (shadow > 0)
          BoxShadow(color: Look.shade, offset: Offset(shadow, shadow)),
      ],
    ),
    child: child,
  );
}

/// A button that sinks onto its shadow while it is held.
class PushButton extends StatefulWidget {
  const PushButton({
    required this.label,
    required this.onTap,
    this.color = Look.card,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  State<PushButton> createState() => _PushButtonState();
}

class _PushButtonState extends State<PushButton> {
  bool _held = false;

  void _hold(bool held) => setState(() => _held = held);

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => _hold(true),
      onTapUp: (_) => _hold(false),
      onTapCancel: () => _hold(false),
      child: Box(
        color: widget.color,
        shadow: _held ? 0 : 4,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
        child: Text(widget.label, style: Look.text(18)),
      ),
    ),
  );
}
