# The demo

One quiz card, built three ways. Press Check on any of them, and hold_still says whether anything jumped.

```
flutter run -d chrome
```

[`test/answer_card_test.dart`](test/answer_card_test.dart) checks the same three cards. To see a real failure, run the
one that is skipped:

```
flutter test --run-skipped --name "no room"
```

The font is Averia Serif Libre by Dan Sayers, under the [Open Font License](fonts/OFL.txt).
