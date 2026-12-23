import 'dart:async';

import 'package:hold_still/every_test.dart';
import 'package:hold_still/hold_still.dart';

/// What the binding found, by test.
final found = <String, List<LayoutFinding>>{};

Future<void> testExecutable(FutureOr<void> Function() testMain) =>
    holdStillInEveryTest(
      testMain,
      knownJumps: 'test/every_test/known_jumps.txt',
      skip: {'skipped by name', 'skipped in every look'},
      report: (test, jumps) => found[test] = jumps,
    );
