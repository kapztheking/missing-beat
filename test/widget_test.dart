import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/main.dart';

void main() {
  testWidgets('home offers offline play', (tester) async {
    await tester.pumpWidget(const MissingBeat());
    expect(find.text('Know your music?'), findsOneWidget);
    expect(find.text('Solo challenge'), findsOneWidget);
    expect(find.text('Online battle · coming soon'), findsOneWidget);
  });
}
