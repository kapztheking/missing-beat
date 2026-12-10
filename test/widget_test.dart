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
}
