# hold_still

[![ci](https://github.com/spaghettigus/hold_still/actions/workflows/ci.yml/badge.svg)](https://github.com/spaghettigus/hold_still/actions/workflows/ci.yml)

A Flutter test that fails when something on screen jumps.

![One quiz card built three ways. With no room for the answer, the Next button jumps 60 pixels and the test fails. With the room held, it stays still. With a glide, it moves smoothly. Both of those pass.](doc/demo.gif)

It watches every text, text field and button after a tap, frame by frame. Smooth motion passes. A jump fails, and the
test says what moved and draws its path. This is a plain login form when both fields are empty:

```
Something moved that should have held still:
  button "Sign in" jumped 40 px down in one frame. 1 more moved with it
  █▁▁▁▁▁▁▁▁▁▁▁
```

[That one and five more, with fixes](doc/common-jumps.md)

## Check the tests you already have

It needs Flutter 3.50 or newer. Install it from here:

```
flutter pub add "dev:hold_still@{git: https://github.com/spaghettigus/hold_still}"
```

Then add `test/flutter_test_config.dart`:

```dart
import 'dart:async';

import 'package:hold_still/every_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) =>
    holdStillInEveryTest(testMain);
```

That checks every tap in every widget test. An app that's been around a while will have some jumps already, so list
them first:

```
HOLD_STILL=update flutter test
```

They go in `test/known_jumps.txt`. From then on a test fails only when something new jumps, or an old jump gets bigger
by more than a pixel. After you fix some, or rename a test, delete the file and list them again.

While something is animating, it draws the frames your tests skip over, and now and then a test minds. Skip that one
by its own description, without its group's:

```dart
holdStillInEveryTest(testMain, skip: {'the test that minds'});
```

I ran it on 16,099 widget tests in [RPGLMS](https://rpglms.com), my learning platform. It found 1,419 jumps. About
100 of them are ones a student would see. More than half are a page changing because somebody asked it to, so read the
list before you fix anything on it.

Seven of those tests pass without it and fail with it. That's what `skip` is for.

A test file that installs a test binding of its own can't run with this. If you have some, put the config in the folder
that holds your widget tests instead of in `test/`.

## Check one tap closely

```dart
testWidgets('nothing jumps when the answer is checked', (tester) async {
  await tester.pumpWidget(const QuizPage());
  await expectHoldsStill(tester, () => tester.tap(find.text('Check')));
});
```

This also catches things that shake, move twice, vanish for a frame, or get swapped for a copy somewhere else. If
something is meant to move, leave it out:

```dart
await expectHoldsStill(tester, tapCheck, ignore: [find.byType(ProgressBar)]);
```

## What counts as a jump

Either the whole move takes fewer than four frames, or one frame moves something more than three times as far as the
frames on either side of it. Growing or shrinking doesn't count.

When it checks your existing tests, it only looks for jumps, and only of 4 pixels or more. `atLeast` changes that.

## What it misses

- It follows what was on screen when you tapped. Something that shows up later and then jumps gets past it.
- It only sees what your test draws. If a photo loads late in the real app, load it late in the test.
- It stops looking when the screen is still, or two seconds after the tap.
- It doesn't watch pictures, unless you can tap them.
- It can't tell when words are there but invisible. A line that types itself in can be reported before anyone can read it.
- It doesn't judge anything in a list that scrolled. In the tests you already have, it leaves drags alone too.
- A bounce or a spring can look like a jump. Leave it out with `ignore`.
- Everything that jumps in the same frame counts as one jump, so a new one can hide behind one you've listed.
- I haven't tried it on Windows.

## How I know it works

I took its rules out one at a time and ran the tests on each broken copy. Every one was caught. CI does it again on
every push, and you can too:

```
dart run tool/break_it.dart
```

## Where it came from

A question card in RPGLMS jumped 54 pixels on a small phone when its next step opened, right where a student was
reading.

First I held the room from the start. Nothing jumped, but some cards sat up to 60% empty. Now the card glides open in
220 milliseconds. The demo above is that same choice, on a plain card.

[More on how I build RPGLMS](https://rpglms.com/engineering/)

Dillon Augustus Simmons, Ed.D.
