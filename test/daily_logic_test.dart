import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/daily_logic.dart';
import 'package:missing_beat/engine.dart';

void main() {
  test('daily uses ten catalogue songs and is stable for a day', () {
    expect(songs.length, greaterThanOrEqualTo(2200));
    final day = DateTime.utc(2026, 12, 9);
    final first = dailySongs(day);
    final second = dailySongs(day);
    expect(first.length, 10);
    expect(
        first.map((s) => s.clue).toList(), second.map((s) => s.clue).toList());
    expect(first.map((s) => s.answer).every((a) => a.isNotEmpty), isTrue);
    expect(utcDay(day), '2026-12-09');
  });
}
