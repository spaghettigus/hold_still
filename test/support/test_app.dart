import 'package:flutter/widgets.dart';

class TestApp extends StatelessWidget {
  const TestApp({required this.home, super.key});

  final Widget home;

  @override
  Widget build(BuildContext context) =>
      Directionality(textDirection: TextDirection.ltr, child: home);
}

class TestButton extends StatelessWidget {
  const TestButton({required this.onPressed, required this.child, super.key});

  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onPressed,
    child: SizedBox(width: 80, height: 40, child: child),
  );
}

class TestPage extends StatelessWidget {
  const TestPage({required this.body, super.key});

  final Widget body;

  @override
  Widget build(BuildContext context) => SizedBox.expand(child: body);
}
