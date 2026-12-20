import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'engine.dart';

String utcDay([DateTime? now]) =>
    (now ?? DateTime.now()).toUtc().toIso8601String().substring(0, 10);

/// Same ordering as the Node server and the web daily: SHA-256 of UTC day, artist, clue, and answer.
List<Song> dailySongs([DateTime? now]) {
  final day = utcDay(now);
  final ranked = [...songs];
  ranked.sort((a, b) {
    final left = sha256
        .convert(utf8.encode('$day${a.artist}${a.clue}${a.answer}'))
        .toString();
    final right = sha256
        .convert(utf8.encode('$day${b.artist}${b.clue}${b.answer}'))
        .toString();
    return left.compareTo(right);
  });
  return ranked.take(10).toList();
}
