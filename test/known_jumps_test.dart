import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hold_still/hold_still.dart';
import 'package:hold_still/src/known_jumps.dart';

LayoutFinding _jump(String element, double down) => LayoutFinding(
  action: '',
  element: element,
  kind: LayoutFindingKind.jump,
  distanceDp: down,
  durationMs: 16,
  atMs: 0,
  edges: EdgeDeltas(top: down, bottom: down),
);

void main() {
  late Directory folder;
  late KnownJumps known;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('hold_still');
    known = KnownJumps(File('${folder.path}/known.txt'));
  });
  tearDown(() => folder.deleteSync(recursive: true));

  test('with no list, every jump is new', () {
    expect(known.newIn('a', [_jump('x', 10)]), hasLength(1));
  });

  test('a listed jump is old until it goes further', () {
    known.add('a', [_jump('x', 10)]);
    expect(known.newIn('a', [_jump('x', 10.4)]), isEmpty);
    expect(known.newIn('a', [_jump('x', 12)]), hasLength(1));
    expect(known.newIn('b', [_jump('x', 10)]), hasLength(1));
  });

  test('two tests with one name share their lines', () {
    known
      ..add('a', [_jump('x', 10), _jump('y', 20)])
      ..add('a', [_jump('x', 30)])
      ..add('a', [_jump('x', 5)])
      ..add('a', []);
    expect(known.file.readAsStringSync(), '30 px\tx\ta\n20 px\ty\ta\n');
  });

  test('a name that ends in px keeps its line', () {
    known
      ..add('a', [_jump('text "10 px', 10)])
      ..add('b', [_jump('x', 20)]);
    expect(known.newIn('a', [_jump('text "10 px', 10)]), isEmpty);
  });

  test('a name with line breaks stays on one line', () {
    known.add('a\n b', [_jump('text "x\ny"', 10)]);
    expect(known.file.readAsLinesSync(), ['10 px\ttext "x y"\ta b']);
    expect(known.newIn('a\n b', [_jump('text "x\ny"', 10)]), isEmpty);
  });
}
