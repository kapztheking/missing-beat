import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/engine.dart';

void finishBattleFeedback(Game game) => game.completeBattleFeedback();

void main() {
  test('new games default to Easy difficulty', () {
    expect(Game(Mode.solo).difficulty, Difficulty.easy);
    expect(Game(Mode.rush).difficulty, Difficulty.easy);
    expect(Game(Mode.duel).difficulty, Difficulty.easy);
    expect(Game(Mode.hangman).difficulty, Difficulty.easy);
  });

  test('Hard mode still accepts a typed missing word', () {
    final g = Game(Mode.solo, difficulty: Difficulty.hard, random: Random(3));
    expect(g.difficulty, Difficulty.hard);
    expect(g.submit(g.song.answer), isTrue);
    expect(g.scores[0], 100);
  });

  test('local battle holds the turn until correct feedback completes', () {
    final g = Game(Mode.duel, playerCount: 2, random: Random(3));
    expect(g.submit(g.song.answer), isTrue);
    expect(g.battleFeedback, 'correct');
    expect(g.active, 0);
    expect(g.submit(g.song.answer), isFalse);
    finishBattleFeedback(g);
    expect(g.battleFeedback, isNull);
    expect(g.active, 1);
  });

  test('correct duel answer switches clock', () {
    final g = Game(Mode.duel);
    expect(g.submit(g.song.answer), true);
    expect(g.battleFeedback, 'correct');
    expect(g.active, 0);
    finishBattleFeedback(g);
    expect(g.active, 1);
    expect(g.scores[0], 100);
    g.tick();
    expect(g.clocks, [45, 44]);
  });

  test('timeout costs a life and keeps a two-player battle going', () {
    final g = Game(Mode.duel);
    for (var i = 0; i < 45; i++) {
      g.tick();
    }
    expect(g.ended, isFalse);
    expect(g.lives, [2, 3]);
    expect(g.battleFeedback, 'timeout');
    expect(g.active, 0);
    finishBattleFeedback(g);
    expect(g.active, 1);
    expect(g.clocks[1], 45);
  });

  test('local battle names default cleanly and trim blanks', () {
    expect(
        localBattleNames(4), ['Player 1', 'Player 2', 'Player 3', 'Player 4']);
    expect(localBattleNames(4, ['Ada', '  ', 'Cy', '']),
        ['Ada', 'Player 2', 'Cy', 'Player 4']);
    expect(localBattleNames(8).last, 'Player 8');
    expect(clampLocalBattlePlayers(1), 2);
    expect(clampLocalBattlePlayers(9), 8);
    final game = Game(Mode.duel, playerCount: 4, playerNames: ['A', 'B']);
    expect(game.playerCount, 4);
    expect(game.playerNames, ['A', 'B', 'Player 3', 'Player 4']);
    expect(game.scores, [0, 0, 0, 0]);
    expect(game.clocks, [45, 45, 45, 45]);
    expect(game.lives, [3, 3, 3, 3]);
  });

  test('four-player correct answers rotate through every seat', () {
    final g = Game(Mode.duel, playerCount: 4, random: Random(11));
    expect(g.active, 0);
    for (var turn = 0; turn < 8; turn++) {
      expect(g.active, turn % 4);
      expect(g.submit(g.song.answer), isTrue);
      expect(g.battleFeedback, 'correct');
      finishBattleFeedback(g);
    }
    expect(g.active, 0);
    expect(g.hits, 8);
    expect(g.scores.every((score) => score > 0), isTrue);
  });

  test('four-player scoring stays with the active player', () {
    final g = Game(Mode.duel, playerCount: 4, random: Random(5));
    expect(g.submit(g.song.answer), isTrue);
    expect(g.scores, [100, 0, 0, 0]);
    expect(g.active, 0);
    finishBattleFeedback(g);
    expect(g.active, 1);
    expect(g.submit('not-the-answer'), isFalse);
    expect(g.battleFeedback, 'wrong');
    finishBattleFeedback(g);
    expect(g.scores, [100, 0, 0, 0]);
    expect(g.lives[1], 2);
    expect(g.active, 1);
    expect(g.submit(g.song.answer), isTrue);
    finishBattleFeedback(g);
    expect(g.scores[1], 100);
    expect(g.active, 2);
  });

  test('four-player timeout costs a life and play continues', () {
    final g = Game(Mode.duel, playerCount: 4, random: Random(2));
    expect(g.submit(g.song.answer), isTrue);
    finishBattleFeedback(g);
    expect(g.active, 1);
    for (var i = 0; i < 45; i++) {
      g.tick();
    }
    expect(g.ended, isFalse);
    expect(g.lives[1], 2);
    expect(g.battleFeedback, 'timeout');
    finishBattleFeedback(g);
    expect(g.active, 2);
    expect(g.scores[0], 100);
  });

  test('four-player ties share a place and a tied result', () {
    final g = Game(Mode.duel, playerCount: 4, random: Random(9));
    g.scores[0] = 200;
    g.scores[1] = 200;
    g.scores[2] = 100;
    g.scores[3] = 0;
    g.ended = true;
    expect(g.standings.map((row) => row.place), [1, 1, 3, 4]);
    expect(g.result, 'Tie: Player 1 & Player 2');
  });

  test('local battle supports two through eight players with three lives', () {
    for (var count = 2; count <= 8; count++) {
      final game = Game(Mode.duel, playerCount: count, random: Random(count));
      expect(game.playerCount, count);
      expect(game.playerNames, [
        for (var i = 0; i < count; i++) 'Player ${i + 1}',
      ]);
      expect(game.lives, List<int>.filled(count, 3));
      expect(game.submit(game.song.answer), isTrue);
      expect(game.active, 0);
      finishBattleFeedback(game);
      expect(game.active, 1);
    }
  });

  test('wrong answers cost lives and eliminate a player at zero', () {
    final g = Game(Mode.duel, playerCount: 3, random: Random(4));
    expect(g.submit('nope'), isFalse);
    expect(g.battleFeedback, 'wrong');
    finishBattleFeedback(g);
    expect(g.lives[0], 2);
    expect(g.active, 0);
    expect(g.submit('still-nope'), isFalse);
    finishBattleFeedback(g);
    expect(g.lives[0], 1);
    expect(g.submit('miss-again'), isFalse);
    expect(g.lives[0], 0);
    expect(g.active, 0);
    finishBattleFeedback(g);
    expect(g.isEliminated(0), isTrue);
    expect(g.justEliminated, 0);
    expect(g.active, 1);
    expect(g.ended, isFalse);
  });

  test('eliminated players are skipped in the turn rotation', () {
    final g = Game(Mode.duel, playerCount: 4, random: Random(6));
    g.lives[1] = 0;
    g.eliminationOrder.add(1);
    expect(g.submit(g.song.answer), isTrue);
    finishBattleFeedback(g);
    expect(g.active, 2);
    expect(g.submit(g.song.answer), isTrue);
    finishBattleFeedback(g);
    expect(g.active, 3);
    expect(g.submit(g.song.answer), isTrue);
    finishBattleFeedback(g);
    expect(g.active, 0);
  });

  test('last player standing wins and later outs rank higher', () {
    final g = Game(Mode.duel, playerCount: 3, random: Random(8));
    g.lives[0] = 1;
    g.lives[1] = 1;
    expect(g.submit('nope'), isFalse);
    finishBattleFeedback(g);
    expect(g.isEliminated(0), isTrue);
    expect(g.active, 1);
    g.clearEliminationNotice();
    expect(g.submit('nah'), isFalse);
    finishBattleFeedback(g);
    expect(g.ended, isTrue);
    expect(g.result, 'Player 3 wins');
    expect(g.standings.map((row) => row.name),
        ['Player 3', 'Player 2', 'Player 1']);
    expect(g.standings.map((row) => row.place), [1, 2, 3]);
  });

  test('a timeout that spends the last life eliminates the player', () {
    final g = Game(Mode.duel, playerCount: 2, random: Random(1));
    g.lives[0] = 1;
    for (var i = 0; i < 45; i++) {
      g.tick();
    }
    expect(g.battleFeedback, 'timeout');
    finishBattleFeedback(g);
    expect(g.ended, isTrue);
    expect(g.result, 'Player 2 wins');
    expect(g.standings.first.name, 'Player 2');
    expect(g.standings.last.eliminated, isTrue);
  });

  test('two-player duel still switches after a correct answer', () {
    final g = Game(Mode.duel, playerCount: 2);
    expect(g.playerCount, 2);
    expect(g.submit(g.song.answer), isTrue);
    expect(g.battleFeedback, 'correct');
    expect(g.active, 0);
    finishBattleFeedback(g);
    expect(g.active, 1);
    expect(g.submit(g.song.answer), isTrue);
    finishBattleFeedback(g);
    expect(g.active, 0);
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
      'Classics',
      'Pop',
      'R&B',
      'Hip-Hop & Rap',
      'Love Songs',
      'Rock',
      'Country',
      'Dance & Club'
    ]);
    expect(songs.length, greaterThanOrEqualTo(2200));
    for (final decade in ['90s', '2000s', '2010s', '2020s']) {
      expect(songCountFor(decade), greaterThanOrEqualTo(300));
    }
    expect(songCountFor('Classics'), greaterThanOrEqualTo(200));
    expect(songCountFor('TikTok Songs'), greaterThanOrEqualTo(150));
    for (final genre in catalogGenreOrder) {
      expect(songCountFor(genre), greaterThanOrEqualTo(150), reason: genre);
    }
    expect(songs.every((song) => song.title.contains(song.answer)), isTrue);
    expect(songCountFor(allSongsCategory), songs.length);
    expect(
        songs.every((song) =>
            catalogEraOrder.contains(song.category) ||
            catalogGenreOrder.contains(song.category)),
        isTrue);
    expect(
        songs.every((song) =>
            song.genres.every((genre) => catalogGenreOrder.contains(genre))),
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
    expect(g.deck.every((song) => songInCategory(song, 'Classics')), isTrue);
    expect(g.deck.length, songCountFor('Classics'));
  });

  test('decade categories filter to their own song pools', () {
    for (final decade in ['90s', '2000s', '2010s', '2020s']) {
      final game = Game(Mode.solo, category: decade);
      expect(game.deck, isNotEmpty);
      expect(game.deck.every((song) => songInCategory(song, decade)), isTrue);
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
    expect(tiktok.deck.every((song) => songInCategory(song, 'TikTok Songs')),
        isTrue);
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
    final allIds = all.deck
        .map((song) => '${song.artist}|${song.clue}|${song.answer}')
        .toSet();
    expect(allIds.length, all.deck.length);
  });

  test('genre and mood categories filter Rush Solo Hangman and Local Battle',
      () {
    for (final genre in catalogGenreOrder) {
      for (final mode in Mode.values) {
        final game = Game(mode, category: genre);
        expect(game.deck, isNotEmpty, reason: '$genre $mode');
        expect(game.deck.every((song) => songInCategory(song, genre)), isTrue,
            reason: '$genre $mode');
        expect(game.deck.length, songCountFor(genre), reason: '$genre $mode');
        final ids = game.deck
            .map((song) => '${song.artist}|${song.clue}|${song.answer}')
            .toSet();
        expect(ids.length, game.deck.length, reason: '$genre $mode');
      }
    }
    expect(
        Game(Mode.rush, category: 'Country').deck.any((song) =>
            song.artist.contains('Wallen') ||
            song.artist.contains('Parton') ||
            song.artist.contains('Cash')),
        isTrue);
    expect(
        Game(Mode.solo, category: 'R&B').deck.any((song) =>
            song.artist.contains('Usher') || song.artist.contains('SZA')),
        isTrue);
    expect(
        Game(Mode.hangman, category: 'Hip-Hop & Rap').deck.any((song) =>
            song.artist.contains('Eminem') || song.artist.contains('Drake')),
        isTrue);
    expect(
        Game(Mode.duel, category: 'Dance & Club').deck.any((song) =>
            song.artist.contains('Avicii') ||
            song.artist.contains('Daft Punk') ||
            song.artist.contains('Calvin Harris')),
        isTrue);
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

  test('easy choices stay cached for the current question', () {
    final g = Game(Mode.solo, difficulty: Difficulty.easy, random: Random(7));
    final first = g.choices();
    expect(first, hasLength(4));
    expect(first.toSet(), hasLength(4));
    expect(first, contains(g.song.answer));
    g.tick();
    expect(identical(g.choices(), first), isTrue);
    expect(g.choices(), first);
    expect(g.submit(g.song.answer), isTrue);
    final next = g.choices();
    expect(next, isNot(same(first)));
    expect(next, contains(g.song.answer));
    for (final option in next) {
      expect(option.length, g.song.answer.length);
    }
  });

  test('easy multiple choice matches answer length for every catalog song', () {
    expect(songs.length, 6736);
    for (final song in songs) {
      final options = easyMultipleChoiceOptions(
        song: song,
        category: allSongsCategory,
        random: Random(song.clue.length * 31 + song.answer.length),
      );
      expect(options, hasLength(4), reason: '${song.title} — ${song.artist}');
      expect(
          options.map((option) => option.toLowerCase()).toSet(), hasLength(4),
          reason: '${song.title} — ${song.artist}');
      expect(options, contains(song.answer),
          reason: '${song.title} — ${song.artist}');
      for (final option in options) {
        expect(option.length, song.answer.length,
            reason: '${song.answer} vs $option');
      }
    }
  });

  test('genre decade buckets stay populated and filter cleanly', () {
    for (final genre in catalogGenreOrder) {
      expect(songCountFor(genre), greaterThanOrEqualTo(150), reason: genre);
      final decades = playableGenreDecades(genre);
      expect(decades, isNotEmpty, reason: genre);
      for (final decade in decades) {
        final category = genreDecadeCategory(genre, decade);
        expect(songCountFor(category), greaterThanOrEqualTo(20),
            reason: category);
        final game = Game(Mode.rush, category: category);
        expect(game.deck, isNotEmpty, reason: category);
        expect(
            game.deck.every((song) => songInCategory(song, category)), isTrue,
            reason: category);
        expect(game.deck.every((song) => song.matchesGenre(genre)), isTrue,
            reason: category);
        expect(game.deck.every((song) => song.decade == decade), isTrue,
            reason: category);
      }
    }
    expect(playableGenreDecades('R&B'), containsAll(['90s', '2000s', '2010s']));
    expect(playableGenreDecades('Pop'), containsAll(['90s', '2000s', '2010s']));
    expect(playableGenreDecades('Hip-Hop & Rap'),
        containsAll(['90s', '2000s', '2010s']));
  });

  test('easy multiple choice stays same-length inside a filtered category', () {
    for (final category in [
      'Classics',
      'Country',
      'TikTok Songs',
      genreDecadeCategory('R&B', '90s'),
      genreDecadeCategory('Pop', '2000s'),
      genreDecadeCategory('Hip-Hop & Rap', '2010s'),
    ]) {
      final pool = songs.where((song) => songInCategory(song, category));
      for (final song in pool) {
        final options = easyMultipleChoiceOptions(
          song: song,
          category: category,
          random: Random(song.answer.length + category.length),
        );
        expect(options, hasLength(4), reason: '$category ${song.title}');
        expect(options, contains(song.answer));
        expect(options.every((option) => option.length == song.answer.length),
            isTrue,
            reason: '$category ${song.answer} $options');
      }
    }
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
