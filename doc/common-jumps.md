# Common jumps, and what fixes them

Each of these runs in [`test/common_jumps_test.dart`](../test/common_jumps_test.dart), both the jump and the fix.

## Form errors push the form down

An error adds a line under its field, so everything below drops. On a plain login form with two empty fields, Sign in
drops 40 pixels. Hold the line open with an empty helper:

```dart
InputDecoration(labelText: 'Email', helperText: ' ')
```

## A button turns into a spinner

The spinner is smaller than the button, so what's below moves up. Keep the button, and keep its label's room:

```dart
FilledButton(
  onPressed: busy ? null : pay,
  child: Stack(
    alignment: Alignment.center,
    children: [
      Visibility.maintain(visible: !busy, child: const Text('Pay')),
      if (busy) const SizedBox.square(dimension: 20, child: CircularProgressIndicator()),
    ],
  ),
)
```

## A message shows up above

Let the room open smoothly. The page still moves, but the eye can follow it:

```dart
AnimatedSize(
  duration: const Duration(milliseconds: 220),
  curve: Curves.easeOutCubic,
  child: offline ? const Text('You are offline') : const SizedBox(),
)
```

## A number gets wider

Going from 9 to 10 pushes the buttons on both sides apart. Give the number a fixed width:

```dart
SizedBox(width: 48, child: Center(child: Text('$count')))
```

## Flutter's own widgets

[`test/material_test.dart`](../test/material_test.dart) runs 23 everyday actions on them, such as opening a dialog, a
drawer or a menu. 21 hold still. The two that don't are filter chips and segmented buttons. When you pick a different
one, the check mark moves to it and the labels shift. `showCheckmark: false` and `showSelectedIcon: false` stop that.
