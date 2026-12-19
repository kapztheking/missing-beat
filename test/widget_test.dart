import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/main.dart';

void main() {
  testWidgets('home offers offline play', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MissingBeat());
    expect(find.text('Know your music?'), findsOneWidget);
    expect(find.text('Rush · 60 seconds'), findsOneWidget);
    expect(find.text('Solo challenge'), findsOneWidget);
    expect(find.text('Online battle · coming soon'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Rush · 60 seconds')).dy, lessThan(tester.getTopLeft(find.text('Solo challenge')).dy));
    expect(tester.getTopLeft(find.text('Solo challenge')).dy, lessThan(tester.getTopLeft(find.text('Daily challenge')).dy));
    expect(tester.getTopLeft(find.text('Daily challenge')).dy, lessThan(tester.getTopLeft(find.text('Online battle · coming soon')).dy));
  });

  testWidgets('letter keys are large enough to tap on an iPhone SE', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MissingBeat());
    await tester.scrollUntilVisible(find.text('Classic Hangman'), 120);
    await tester.tap(find.text('Classic Hangman'));
    await tester.pump();
    final key = find.byKey(const ValueKey('letter-A'));
    expect(key, findsOneWidget);
    final size = tester.getSize(key);
    expect(size.width, greaterThan(24));
    expect(size.height, greaterThanOrEqualTo(44));
    expect(tester.getRect(find.byKey(const ValueKey('letter-Q'))).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(find.byKey(const ValueKey('letter-P'))).right, lessThanOrEqualTo(320));
  });

  Future<void> expectQwertyRows(WidgetTester tester, Size surface) async {
    await tester.binding.setSurfaceSize(surface);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MissingBeat());
    await tester.scrollUntilVisible(find.text('Classic Hangman'), 120);
    await tester.tap(find.text('Classic Hangman'));
    await tester.pump();

    const rows = [
      ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
      ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
      ['Z', 'X', 'C', 'V', 'B', 'N', 'M'],
    ];
    for (final letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) {
      expect(find.byKey(ValueKey('letter-$letter')), findsOneWidget);
    }

    Offset pos(String letter) => tester.getTopLeft(find.byKey(ValueKey('letter-$letter')));
    Size keySize(String letter) => tester.getSize(find.byKey(ValueKey('letter-$letter')));
    final expectedSize = keySize('Q');
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      final y = pos(row.first).dy;
      for (var i = 0; i < row.length; i++) {
        expect(pos(row[i]).dy, closeTo(y, 0.5));
        expect(keySize(row[i]), expectedSize);
        if (i > 0) expect(pos(row[i]).dx, greaterThan(pos(row[i - 1]).dx));
      }
      if (r > 0) expect(pos(row.first).dy, greaterThan(pos(rows[r - 1].first).dy));
    }
    expect(pos('A').dx, greaterThan(pos('Q').dx));
    expect(pos('Z').dx, greaterThan(pos('A').dx));
    expect(tester.getRect(find.byKey(const ValueKey('letter-Q'))).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(find.byKey(const ValueKey('letter-P'))).right, lessThanOrEqualTo(surface.width));
  }

  testWidgets('letter keys render in QWERTY rows on a standard iPhone', (tester) async {
    await expectQwertyRows(tester, const Size(390, 844));
  });

  testWidgets('letter keys render in QWERTY rows on a compact iPhone', (tester) async {
    await expectQwertyRows(tester, const Size(320, 568));
  });

  testWidgets('guessed letter keys stay disabled', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MissingBeat());
    await tester.scrollUntilVisible(find.text('Classic Hangman'), 120);
    await tester.tap(find.text('Classic Hangman'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('letter-Q')));
    await tester.pump();
    final button = tester.widget<OutlinedButton>(find.byKey(const ValueKey('letter-Q')));
    expect(button.onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.byKey(const ValueKey('letter-W'))).onPressed, isNotNull);
  });
}
