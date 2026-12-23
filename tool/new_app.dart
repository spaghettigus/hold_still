/// Follows the README in a brand new app, and checks that it does what it says.
///
///     dart run tool/new_app.dart
library;

import 'dart:io';

const _login = '''
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('NAME', (tester) async {
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: form,
            child: Column(
              children: [
                for (final label in ['Email', 'Password'])
                  TextFormField(
                    decoration: InputDecoration(labelText: label),
                    validator: (_) => 'Enter it',
                  ),
                FilledButton(
                  onPressed: () => form.currentState!.validate(),
                  child: const Text('Sign in'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter it'), findsNWidgets(2));
  });
}
''';

Future<void> main() async {
  final package = Directory.current.path;
  final readme = File('$package/README.md').readAsStringSync();
  final code = RegExp(
    r'```(\w*)\n(.*?)```',
    dotAll: true,
  ).allMatches(readme).map((m) => m[2]!).toList();
  final config = code.firstWhere((c) => c.contains('testExecutable'));
  final failure = code.firstWhere((c) => c.startsWith('Something moved'));

  final flutter = Platform.environment['FLUTTER'] ?? 'flutter';
  final folder = Directory.systemTemp.createTempSync('hold_still_app_');
  final app = '${folder.path}/app';
  Future<(int, String)> run(
    List<String> args, {
    String? at,
    Map<String, String>? environment,
  }) async {
    final run = await Process.run(
      flutter,
      args,
      workingDirectory: at ?? app,
      environment: environment,
    );
    return (run.exitCode, '${run.stdout}${run.stderr}');
  }

  var failed = false;
  Future<void> step(
    String what,
    bool passes, {
    String? says,
    Map<String, String>? environment,
  }) async {
    final (code, out) = await run([
      'test',
      '--reporter=compact',
    ], environment: environment);
    final ok = (code == 0) == passes && (says == null || out.contains(says));
    stdout.writeln('${ok ? 'ok   ' : 'WRONG'} $what');
    if (!ok) {
      failed = true;
      stdout.writeln(out);
    }
  }

  try {
    await run(['create', '--empty', '--platforms=web', 'app'], at: folder.path);
    final (added, why) = await run([
      'pub',
      'add',
      'dev:hold_still@{path: $package}',
    ]);
    if (added != 0) throw StateError(why);
    Directory('$app/test').createSync();
    File('$app/test/flutter_test_config.dart').writeAsStringSync(config);
    void test(String name) =>
        File('$app/test/${name.replaceAll(' ', '_')}_test.dart')
            .writeAsStringSync(_login.replaceFirst('NAME', name));

    test('signs in');
    // The README leaves out the indent the test runner adds.
    await step(
      'a jump fails, in the words of the README',
      false,
      says: failure.trimRight().split('\n').join('\n'),
    );
    await step('listing passes', true, environment: {'HOLD_STILL': 'update'});
    await step('a listed jump passes', true);
    test('signs in again');
    await step('a new one fails', false, says: 'Sign in');
  } finally {
    folder.deleteSync(recursive: true);
  }
  if (failed) exitCode = 1;
}
