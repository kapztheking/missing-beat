import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/engine.dart';

void main() {
  test('correct duel answer switches clock', () {
    final g = Game(Mode.duel);
    expect(g.submit(g.song.answer), true);
    expect(g.active, 1);
    expect(g.scores[0], 100);
    g.tick();
    expect(g.clocks, [45, 44]);
  });

  test('timeout ends match', () {
    final g = Game(Mode.duel);
    for (var i = 0; i < 45; i++) {
      g.tick();
    }
    expect(g.ended, true);
    expect(g.result, 'Player 2 wins');
  });

  test('letters solve puzzle', () {
    final g = Game(Mode.hangman);
    for (final c in g.song.answer.toUpperCase().split('').toSet()) {
      g.letter(c);
    }
    expect(g.scores[0], 100);
  });

  test('hangman loss ends the run and records the missed song', () {
    final g = Game(Mode.hangman);
    final current = g.song;
    final wrong = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
        .split('')
        .where((letter) => !current.answer.toUpperCase().contains(letter))
        .take(6);
    for (final letter in wrong) {
      g.letter(letter);
    }
    expect(g.ended, isTrue);
    expect(g.misses, 6);
    expect(g.index, 0);
    expect(g.missedSong, same(current));
    expect(g.result, 'Game Over');
    expect(g.scores[0], 0);
    expect(g.level, 1);
  });

  test('pass costs five seconds', () {
    final g = Game(Mode.solo);
    g.pass();
    expect(g.clocks[0], 55);
  });

  test('catalog categories stay well populated', () {
    expect(playableCategories(), [
      allSongsCategory,
      'TikTok Songs',
      '2020s',
      '2010s',
      '2000s',
      '90s',
      'Classics'
    ]);
    expect(songs.length, greaterThanOrEqualTo(2200));
    for (final decade in ['90s', '2000s', '2010s', '2020s']) {
      expect(songCountFor(decade), greaterThanOrEqualTo(300));
    }
    expect(songCountFor('Classics'), greaterThanOrEqualTo(200));
    expect(songCountFor('TikTok Songs'), greaterThanOrEqualTo(150));
    expect(songs.every((song) => song.title.contains(song.answer)), isTrue);
    expect(songCountFor(allSongsCategory), songs.length);
    expect(
        songs.every((song) =>
            song.category == 'Classics' ||
            song.category == '90s' ||
            song.category == '2000s' ||
            song.category == '2010s' ||
            song.category == '2020s' ||
            song.category == 'TikTok Songs'),
        isTrue);
    final identities = songs
        .map((song) => '${song.artist}|${song.clue}|${song.answer}')
        .toSet();
    expect(identities.length, songs.length);
    final songEntries = songs
        .map((song) => '${song.artist}|${song.title}'.toLowerCase())
        .toSet();
    expect(songEntries.length, songs.length);
    final clueAnswers = songs
        .map((song) => '${song.clue}|${song.answer}'.toLowerCase())
        .toSet();
    expect(clueAnswers.length, songs.length);
    final clues = songs
        .where((song) => song.clue != '___')
        .map((song) => song.clue.toLowerCase())
        .toSet();
    expect(clues.length, songs.where((song) => song.clue != '___').length);
  });

  test('chosen category filters the round song pool', () {
    final g = Game(Mode.rush, category: 'Classics');
    expect(g.deck, isNotEmpty);
    expect(g.deck.every((song) => song.category == 'Classics'), isTrue);
    expect(g.deck.length, songCountFor('Classics'));
  });

  test('decade categories filter to their own song pools', () {
    for (final decade in ['90s', '2000s', '2010s', '2020s']) {
      final game = Game(Mode.solo, category: decade);
      expect(game.deck, isNotEmpty);
      expect(game.deck.every((song) => song.category == decade), isTrue);
      expect(game.deck.length, songCountFor(decade));
    }
    expect(
        Game(Mode.rush, category: '90s')
            .deck
            .any((song) => song.artist == 'Nirvana'),
        isTrue);
    expect(
        Game(Mode.rush, category: '2000s')
            .deck
            .any((song) => song.title == 'Poker Face'),
        isTrue);
    expect(
        Game(Mode.rush, category: '2010s')
            .deck
            .any((song) => song.title == 'Shape of You'),
        isTrue);
    expect(
        Game(Mode.rush, category: '2020s').deck.any((song) =>
            song.artist == 'Miley Cyrus' ||
            song.title == 'As It Was' ||
            song.artist == 'Benson Boone'),
        isTrue);
  });

  test('TikTok Songs filters cleanly and All Songs keeps the full library', () {
    final tiktok = Game(Mode.solo, category: 'TikTok Songs');
    expect(tiktok.deck, isNotEmpty);
    expect(
        tiktok.deck.every((song) => song.category == 'TikTok Songs'), isTrue);
    expect(tiktok.deck.length, songCountFor('TikTok Songs'));
    expect(
        tiktok.deck.any((song) =>
            song.artist == 'Sabrina Carpenter' ||
            song.title.toLowerCase().contains('espresso')),
        isTrue);
    expect(
        tiktok.deck.any((song) =>
            song.artist == 'Fleetwood Mac' && song.answer == 'Dreams'),
        isTrue);
    expect(tiktok.deck.any((song) => song.artist == 'Kate Bush'), isTrue);
    expect(tiktok.deck.any((song) => song.artist == 'Sophie Ellis-Bextor'),
        isTrue);

    final all = Game(Mode.rush, category: allSongsCategory);
    expect(all.deck.length, songs.length);
    expect(all.deck.where((song) => song.category == 'TikTok Songs').length,
        songCountFor('TikTok Songs'));
  });

  test('timeout records the missed song title and artist', () {
    final g = Game(Mode.solo);
    final current = g.song;
    for (var i = 0; i < 60; i++) {
      g.tick();
    }
    expect(g.ended, isTrue);
    expect(g.missedSong, same(current));
    expect(
        g.missedSong!.title, current.clue.replaceFirst('___', current.answer));
    expect(g.missedSong!.artist, current.artist);
  });

  test('level starts at 1 and rises every three correct answers', () {
    final g = Game(Mode.solo);
    expect(g.level, 1);
    for (var i = 0; i < 3; i++) {
      expect(g.submit(g.song.answer), isTrue);
    }
    expect(g.hits, 3);
    expect(g.level, 2);
    for (var i = 0; i < 3; i++) {
      expect(g.submit(g.song.answer), isTrue);
    }
    expect(g.level, 3);
  });
}
