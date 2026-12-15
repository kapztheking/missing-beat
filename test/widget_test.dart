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
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
  });
}
