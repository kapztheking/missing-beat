import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/artist_photos.dart';
import 'package:missing_beat/engine.dart';
import 'package:missing_beat/instrumental_service.dart';
import 'package:missing_beat/main.dart';
import 'package:missing_beat/music.dart';
import 'package:missing_beat/profile_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpPastSplash(WidgetTester tester) async {
  await tester.pumpWidget(const MissingBeat());
  expect(find.text('Know your music?'), findsNothing);
  await tester.pump(const Duration(milliseconds: 3000));
  await tester.pump(const Duration(milliseconds: 280));
}

Future<void> chooseDifficulty(WidgetTester tester, String label) async {
  expect(find.text('Choose difficulty'), findsOneWidget);
  final key = label.startsWith('Hard')
      ? const ValueKey('difficulty-hard')
      : const ValueKey('difficulty-easy');
  await tester.tap(find.byKey(key));
  await tester.pump();
}

Future<void> startMode(WidgetTester tester, String modeLabel,
    {String category = allSongsCategory,
    String difficultyLabel = 'Easy · multiple choice'}) async {
  await tester.scrollUntilVisible(find.text(modeLabel), 120);
  await tester.ensureVisible(find.text(modeLabel));
  await tester.pump();
  await tester.tap(find.text(modeLabel));
  await tester.pump();
  expect(find.text('Choose difficulty'), findsOneWidget);
  expect(find.byKey(const ValueKey('difficulty-easy')), findsOneWidget);
  expect(find.byKey(const ValueKey('difficulty-hard')), findsOneWidget);
  await chooseDifficulty(tester, difficultyLabel);
  expect(find.text('Choose a category'), findsOneWidget);
  await tester.tap(find.byKey(ValueKey('category-$category')));
  await tester.pump();
  if (catalogGenreOrder.contains(category)) {
    await tester.tap(find.byKey(ValueKey('genre-all-$category')));
    await tester.pump();
  }
}

Key currentSongKey(Song song) =>
    ValueKey('current-song-${song.artist}|${song.clue}|${song.answer}');

Song songOnScreen() {
  final keyed = songs
      .where((song) => find.byKey(currentSongKey(song)).evaluate().isNotEmpty)
      .toList();
  if (keyed.length == 1) return keyed.single;
  if (keyed.length > 1) {
    fail('Multiple current-song keys were visible: '
        '${keyed.map((song) => song.title).join(', ')}');
  }

  final candidates = songs
      .where((song) =>
          find.text(song.clue).evaluate().isNotEmpty &&
          find.text(song.artist).evaluate().isNotEmpty)
      .toList();
  if (candidates.length == 1) return candidates.single;
  final masked = candidates.where((song) {
    final blank = List.filled(song.answer.length, '_').join(' ');
    return find.text(blank).evaluate().isNotEmpty ||
        find.text(song.answer).evaluate().isNotEmpty;
  }).toList();
  if (masked.length == 1) return masked.single;
  final withCategory = (masked.isEmpty ? candidates : masked)
      .where((song) => find.text(song.category).evaluate().isNotEmpty)
      .toList();
  if (withCategory.length == 1) return withCategory.single;
  fail('Could not uniquely identify the song on screen '
      '(${withCategory.length} candidates).');
}

Future<void> loseHangmanLives(WidgetTester tester, Song song) async {
  final wrong = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
      .split('')
      .where((letter) => !song.answer.toUpperCase().contains(letter))
      .take(6)
      .toList();
  expect(wrong, hasLength(6));
  for (final letter in wrong) {
    await tester.tap(find.byKey(ValueKey('letter-$letter')));
    await tester.pump();
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ProfileStore.resetForTests();
    await ProfileStore.ensureLoaded();
    ArtistPhotos.resetForTests();
    InstrumentalService.resetForTests();
    GameMusic.instance.resetForTests();
  });

  tearDown(() {
    ArtistPhotos.resetForTests();
    InstrumentalService.resetForTests();
    GameMusic.instance.resetForTests();
  });

  testWidgets('splash shows the logo for three seconds, then home',
      (tester) async {
    await tester.pumpWidget(const MissingBeat());
    expect(find.byType(Image), findsWidgets);
    expect(find.text('How well do you know song titles?'), findsOneWidget);
    expect(find.text('Know your music?'), findsNothing);
    await tester.pump(const Duration(milliseconds: 2999));
    expect(find.text('How well do you know song titles?'), findsOneWidget);
    expect(find.text('Know your music?'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('Know your music?'), findsOneWidget);
  });

  testWidgets('splash tagline stays centered under the logo on iPhone sizes',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const [Size(320, 568), Size(390, 844), Size(430, 932)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(const MissingBeat());
      final logo = tester.getRect(find.byType(Image).first);
      final tagline =
          tester.getRect(find.text('How well do you know song titles?'));
      expect(tagline.top, greaterThan(logo.bottom));
      expect(tagline.left, greaterThanOrEqualTo(16));
      expect(tagline.right, lessThanOrEqualTo(size.width - 16));
      expect((tagline.center.dx - size.width / 2).abs(), lessThan(1));
      expect(tagline.bottom, lessThan(size.height));
    }
  });

  testWidgets('splash timer is cancelled when the widget is disposed',
      (tester) async {
    await tester.pumpWidget(const MissingBeat());
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 3000));
  });

  testWidgets('home offers offline play', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    expect(find.text('Know your music?'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-pill')), findsOneWidget);
    expect(find.text('Set your name'), findsOneWidget);
    expect(find.text('Rush · 60 seconds'), findsOneWidget);
    expect(find.text('Solo challenge'), findsOneWidget);
    expect(find.text('Local head-to-head'), findsOneWidget);
    expect(find.text('Local battle · 2–8 players'), findsOneWidget);
    expect(find.text('Party Room · coming soon'), findsOneWidget);
    expect(find.text('Difficulty'), findsNothing);
    expect(find.text('Easy · multiple choice'), findsNothing);
    expect(find.text('Online battle · coming soon'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Rush · 60 seconds')).dy,
        lessThan(tester.getTopLeft(find.text('Solo challenge')).dy));
    expect(tester.getTopLeft(find.text('Solo challenge')).dy,
        lessThan(tester.getTopLeft(find.text('Local head-to-head')).dy));
    expect(
        tester.getTopLeft(find.text('Local head-to-head')).dy,
        lessThan(
            tester.getTopLeft(find.text('Local battle · 2–8 players')).dy));
    expect(tester.getTopLeft(find.text('Local battle · 2–8 players')).dy,
        lessThan(tester.getTopLeft(find.text('Party Room · coming soon')).dy));
    expect(tester.getTopLeft(find.text('Party Room · coming soon')).dy,
        lessThan(tester.getTopLeft(find.text('Daily challenge')).dy));
    expect(
        tester.getTopLeft(find.text('Daily challenge')).dy,
        lessThan(
            tester.getTopLeft(find.text('Online battle · coming soon')).dy));
  });

  testWidgets('tapping a mode opens the category picker before play',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await tester.tap(find.text('Rush · 60 seconds'));
    await tester.pump();
    expect(find.text('Choose difficulty'), findsOneWidget);
    expect(find.text('Easy · multiple choice'), findsOneWidget);
    expect(find.text('Hard · type the word'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('difficulty-easy')));
    await tester.pump();
    expect(find.text('Choose a category'), findsOneWidget);
    expect(find.text('All Songs · ${songCountFor(allSongsCategory)} songs'),
        findsOneWidget);
    expect(find.text('TikTok Songs · ${songCountFor('TikTok Songs')} songs'),
        findsOneWidget);
    expect(find.text('2020s · ${songCountFor('2020s')} songs'), findsOneWidget);
    expect(find.text('2010s · ${songCountFor('2010s')} songs'), findsOneWidget);
    expect(find.text('2000s · ${songCountFor('2000s')} songs'), findsOneWidget);
    expect(find.text('90s · ${songCountFor('90s')} songs'), findsOneWidget);
    expect(find.text('Classics · ${songCountFor('Classics')} songs'),
        findsOneWidget);
    expect(find.text('All & Eras'), findsOneWidget);
    expect(find.text('Genres & Moods'), findsOneWidget);
    for (final genre in catalogGenreOrder) {
      expect(
          find.text('$genre · ${songCountFor(genre)} songs'), findsOneWidget);
    }
    expect(
        tester
            .getTopLeft(find
                .text('All Songs · ${songCountFor(allSongsCategory)} songs'))
            .dy,
        lessThan(tester
            .getTopLeft(find
                .text('TikTok Songs · ${songCountFor('TikTok Songs')} songs'))
            .dy));
    expect(
        tester
            .getTopLeft(find
                .text('TikTok Songs · ${songCountFor('TikTok Songs')} songs'))
            .dy,
        lessThan(tester
            .getTopLeft(find.text('2020s · ${songCountFor('2020s')} songs'))
            .dy));
    expect(
        tester
            .getTopLeft(find.text('2020s · ${songCountFor('2020s')} songs'))
            .dy,
        lessThan(tester
            .getTopLeft(find.text('2010s · ${songCountFor('2010s')} songs'))
            .dy));
    expect(
        tester
            .getTopLeft(find.text('2010s · ${songCountFor('2010s')} songs'))
            .dy,
        lessThan(tester
            .getTopLeft(find.text('2000s · ${songCountFor('2000s')} songs'))
            .dy));
    expect(
        tester
            .getTopLeft(find.text('2000s · ${songCountFor('2000s')} songs'))
            .dy,
        lessThan(tester
            .getTopLeft(find.text('90s · ${songCountFor('90s')} songs'))
            .dy));
    expect(
        tester.getTopLeft(find.text('90s · ${songCountFor('90s')} songs')).dy,
        lessThan(tester
            .getTopLeft(
                find.text('Classics · ${songCountFor('Classics')} songs'))
            .dy));
    expect(
        tester
            .getTopLeft(
                find.text('Classics · ${songCountFor('Classics')} songs'))
            .dy,
        lessThan(tester.getTopLeft(find.text('Genres & Moods')).dy));
    expect(
        tester.getTopLeft(find.text('Pop · ${songCountFor('Pop')} songs')).dy,
        lessThan(tester
            .getTopLeft(find.text('R&B · ${songCountFor('R&B')} songs'))
            .dy));
    expect(
        tester
            .getTopLeft(find.text('Country · ${songCountFor('Country')} songs'))
            .dy,
        lessThan(tester
            .getTopLeft(find
                .text('Dance & Club · ${songCountFor('Dance & Club')} songs'))
            .dy));
    expect(find.byKey(const ValueKey('letter-Q')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('category-Classics')));
    await tester.pump();
    expect(find.text('Classics'), findsWidgets);
    expect(find.text('Level 1'), findsOneWidget);
    expect(songInCategory(songOnScreen(), 'Classics'), isTrue);
  });

  testWidgets('letter keys are large enough to tap on an iPhone SE',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Classic Hangman');
    final key = find.byKey(const ValueKey('letter-A'));
    expect(key, findsOneWidget);
    final size = tester.getSize(key);
    expect(size.width, greaterThan(24));
    expect(size.height, greaterThanOrEqualTo(44));
    expect(tester.getRect(find.byKey(const ValueKey('letter-Q'))).left,
        greaterThanOrEqualTo(0));
    expect(tester.getRect(find.byKey(const ValueKey('letter-P'))).right,
        lessThanOrEqualTo(320));
  });

  Future<void> expectQwertyRows(WidgetTester tester, Size surface) async {
    await tester.binding.setSurfaceSize(surface);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Classic Hangman');

    const rows = [
      ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
      ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
      ['Z', 'X', 'C', 'V', 'B', 'N', 'M'],
    ];
    for (final letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) {
      expect(find.byKey(ValueKey('letter-$letter')), findsOneWidget);
    }

    Offset pos(String letter) =>
        tester.getTopLeft(find.byKey(ValueKey('letter-$letter')));
    Size keySize(String letter) =>
        tester.getSize(find.byKey(ValueKey('letter-$letter')));
    final expectedSize = keySize('Q');
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      final y = pos(row.first).dy;
      for (var i = 0; i < row.length; i++) {
        expect(pos(row[i]).dy, closeTo(y, 0.5));
        expect(keySize(row[i]), expectedSize);
        if (i > 0) expect(pos(row[i]).dx, greaterThan(pos(row[i - 1]).dx));
      }
      if (r > 0) {
        expect(pos(row.first).dy, greaterThan(pos(rows[r - 1].first).dy));
      }
    }
    expect(pos('A').dx, greaterThan(pos('Q').dx));
    expect(pos('Z').dx, greaterThan(pos('A').dx));
    expect(tester.getRect(find.byKey(const ValueKey('letter-Q'))).left,
        greaterThanOrEqualTo(0));
    expect(tester.getRect(find.byKey(const ValueKey('letter-P'))).right,
        lessThanOrEqualTo(surface.width));
  }

  testWidgets('letter keys render in QWERTY rows on a standard iPhone',
      (tester) async {
    await expectQwertyRows(tester, const Size(390, 844));
  });

  testWidgets('letter keys render in QWERTY rows on a compact iPhone',
      (tester) async {
    await expectQwertyRows(tester, const Size(320, 568));
  });

  testWidgets('guessed letter keys stay disabled', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Classic Hangman');
    await tester.tap(find.byKey(const ValueKey('letter-Q')));
    await tester.pump();
    final button =
        tester.widget<OutlinedButton>(find.byKey(const ValueKey('letter-Q')));
    expect(button.onPressed, isNull);
    expect(
        tester
            .widget<OutlinedButton>(find.byKey(const ValueKey('letter-W')))
            .onPressed,
        isNotNull);
  });

  testWidgets('three correct answers raise the level without blocking play',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Solo challenge');
    expect(find.text('Level 1'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      final song = songOnScreen();
      await tester.tap(find.widgetWithText(FilledButton, song.answer));
      await tester.pump();
    }
    expect(find.text('Level 2'), findsOneWidget);
    expect(find.text('Level Up!'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('letter-Q')));
    await tester.pump();
    expect(find.byKey(const ValueKey('letter-Q')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Level Up!'), findsNothing);
  });

  testWidgets('game over shows the missed song title and artist',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Rush · 60 seconds');
    final song = songOnScreen();
    await tester.pump(const Duration(seconds: 60));
    expect(find.text('Challenge complete'), findsOneWidget);
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('The answer was: ${song.title} — ${song.artist}'),
        findsOneWidget);
    expect(
        songs.where((candidate) =>
            candidate.title == song.title && candidate.artist == song.artist),
        hasLength(1));
  });

  testWidgets(
      'hangman game over shows the missed song and Play Again starts fresh',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Classic Hangman');
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('Score 0'), findsOneWidget);
    expect(find.text('Lives 6'), findsOneWidget);
    final song = songOnScreen();
    await loseHangmanLives(tester, song);
    expect(find.text('Game Over'), findsOneWidget);
    expect(find.text('You ran out of lives'), findsOneWidget);
    expect(find.text('The answer was: ${song.title} — ${song.artist}'),
        findsOneWidget);
    expect(find.text('Score: 0'), findsOneWidget);
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('Play Again'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-Q')), findsNothing);
    await tester.tap(find.text('Play Again'));
    await tester.pump();
    expect(find.text('Game Over'), findsNothing);
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('Score 0'), findsOneWidget);
    expect(find.text('Lives 6'), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-Q')), findsOneWidget);
    expect(songOnScreen().clue, isNotEmpty);
  });

  testWidgets('category picker stays reachable on a compact iPhone SE',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    for (final mode in [
      'Rush · 60 seconds',
      'Solo challenge',
      'Local head-to-head',
      'Local battle · 2–8 players',
      'Classic Hangman'
    ]) {
      await tester.scrollUntilVisible(find.text(mode), 120);
      await tester.ensureVisible(find.text(mode));
      await tester.pump();
      await tester.tap(find.text(mode));
      await tester.pump();
      expect(find.text('Choose difficulty'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('difficulty-easy')));
      await tester.pump();
      final picker = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Choose a category'), 80,
          scrollable: picker);
      expect(find.text('Choose a category'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('All & Eras'), 80,
          scrollable: picker);
      expect(find.text('All & Eras'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Genres & Moods'), 80,
          scrollable: picker);
      expect(find.text('Genres & Moods'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('All & Eras'), -80,
          scrollable: picker);
      for (final category in playableCategories()) {
        final label =
            '${categoryLabel(category)} · ${songCountFor(category)} songs';
        await tester.scrollUntilVisible(find.text(label), 80,
            scrollable: picker);
        expect(find.text(label), findsOneWidget);
        final rect = tester.getRect(find.text(label));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
      }
      await tester.scrollUntilVisible(find.text('Back'), 80,
          scrollable: picker);
      await tester.ensureVisible(find.text('Back'));
      await tester.pump();
      await tester.tap(find.text('Back'));
      await tester.pump();
      expect(find.text('Choose difficulty'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pump();
      expect(find.text('Know your music?'), findsOneWidget);
    }
  });

  testWidgets('decade category starts a 2020s round', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Rush · 60 seconds', category: '2020s');
    expect(find.text('2020s'), findsWidgets);
    expect(songInCategory(songOnScreen(), '2020s'), isTrue);
  });

  testWidgets('genre category starts a Country round', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Rush · 60 seconds', category: 'Country');
    expect(find.text('Country'), findsWidgets);
    expect(songOnScreen().matchesCategory('Country'), isTrue);
    expect(find.byKey(const ValueKey('letter-Q')), findsOneWidget);
  });

  testWidgets('TikTok Songs category starts a TikTok round', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Solo challenge', category: 'TikTok Songs');
    expect(find.text('TikTok Songs'), findsWidgets);
    expect(songOnScreen().category, 'TikTok Songs');
    expect(find.byKey(const ValueKey('artist-background')), findsOneWidget);
  });

  testWidgets('artist background falls back when lookup returns nothing',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ArtistPhotos.resetForTests(resolver: (_) async => null);
    await pumpPastSplash(tester);
    await startMode(tester, 'Classic Hangman');
    await tester.pump();
    expect(find.byKey(const ValueKey('artist-background')), findsOneWidget);
    expect(find.byKey(const ValueKey('artist-fallback')), findsWidgets);
    expect(find.byKey(const ValueKey('letter-Q')), findsOneWidget);
    expect(songOnScreen().clue, isNotEmpty);
  });

  testWidgets(
      'artist background renders a resolved portrait without blocking play',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ArtistPhotos.resetForTests(
        resolver: (_) async => 'https://example.invalid/artist.jpg');
    await pumpPastSplash(tester);
    await startMode(tester, 'Rush · 60 seconds');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('artist-background')), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    expect(find.byKey(const ValueKey('letter-Q')), findsOneWidget);
    expect(find.text('Level 1'), findsOneWidget);
  });

  testWidgets('home stays playable and profiles can be created and switched',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    expect(find.text('Set your name'), findsOneWidget);
    expect(find.text('Rush · 60 seconds'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-pill')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('profile-name-field')), 'Kapil');
    await tester.tap(find.byKey(const ValueKey('profile-save')));
    await tester.pumpAndSettle();
    expect(find.text('Playing as Kapil'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-pill')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('profile-name-field')), 'Maya');
    await tester.tap(find.byKey(const ValueKey('profile-add')));
    await tester.pumpAndSettle();
    expect(find.text('Playing as Maya'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-pill')));
    await tester.pumpAndSettle();
    final kapil = ProfileStore.profiles
        .firstWhere((profile) => profile.displayName == 'Kapil');
    await tester.tap(find.byKey(ValueKey('profile-switch-${kapil.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Playing as Kapil'), findsOneWidget);
    await startMode(tester, 'Classic Hangman');
    expect(find.text('Level 1'), findsOneWidget);
  });

  testWidgets('hangman personal best is stored on the active profile',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await ProfileStore.create('Kapil');
    await pumpPastSplash(tester);
    expect(find.text('Playing as Kapil'), findsOneWidget);
    await startMode(tester, 'Classic Hangman');
    final first = songOnScreen();
    for (final letter in first.answer.toUpperCase().split('').toSet()) {
      await tester.tap(find.byKey(ValueKey('letter-$letter')));
      await tester.pump();
    }
    final missed = songOnScreen();
    await loseHangmanLives(tester, missed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Game Over'), findsOneWidget);
    expect(find.text('New Personal Best!'), findsOneWidget);
    expect(find.textContaining('Your best:'), findsOneWidget);
    expect(ProfileStore.active.bestHangman, greaterThan(0));
    await tester.tap(find.text('Play Again'));
    await tester.pump();
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('Score 0'), findsOneWidget);
    expect(find.text('Lives 6'), findsOneWidget);
  });

  testWidgets(
      'easy multiple-choice buttons stay mounted and ordered across timer ticks',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Solo challenge');
    final song = songOnScreen();
    Finder choiceButtons() => find.byWidgetPredicate((widget) {
          final key = widget.key;
          return widget is FilledButton &&
              key is ValueKey<String> &&
              key.value.startsWith('easy-choice-');
        });
    List<String> choiceOrder() => tester
        .widgetList<FilledButton>(choiceButtons())
        .map((button) => (button.child as Text).data!)
        .toList();
    final labels = choiceOrder();
    expect(labels, hasLength(4));
    expect(labels, contains(song.answer));
    expect(labels.every((label) => label.length == song.answer.length), isTrue);
    expect(choiceButtons(), findsNWidgets(4));
    final elements = [
      for (final label in labels)
        tester.element(find.byKey(ValueKey('easy-choice-$label')))
    ];
    for (var tick = 0; tick < 3; tick++) {
      await tester.pump(const Duration(seconds: 1));
      expect(choiceButtons(), findsNWidgets(4));
      expect(choiceOrder(), labels);
      for (var i = 0; i < labels.length; i++) {
        final finder = find.byKey(ValueKey('easy-choice-${labels[i]}'));
        expect(finder, findsOneWidget);
        expect(tester.element(finder), same(elements[i]));
        expect(tester.getSize(finder).height, greaterThan(0));
        expect(find.text(labels[i]), findsWidgets);
      }
      expect(songOnScreen().answer, song.answer);
    }
  });

  testWidgets('launching the app starts a new game in Easy multiple choice',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Solo challenge');
    final song = songOnScreen();
    expect(find.byKey(ValueKey('easy-choice-${song.answer}')), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Submit'), findsNothing);
    await tester.tap(find.byKey(ValueKey('easy-choice-${song.answer}')));
    await tester.pump();
    expect(find.text('Score 100'), findsOneWidget);
  });

  testWidgets('players can switch to Hard mode and type the missing word',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startMode(tester, 'Solo challenge',
        difficultyLabel: 'Hard · type the word');
    final song = songOnScreen();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
    expect(find.byKey(ValueKey('easy-choice-${song.answer}')), findsNothing);
    await tester.enterText(find.byType(TextField), song.answer);
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(find.text('Score 100'), findsOneWidget);
  });

  testWidgets('category setup can switch difficulty before the round starts',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await tester.tap(find.text('Rush · 60 seconds'));
    await tester.pump();
    expect(find.text('Choose difficulty'), findsOneWidget);
    await chooseDifficulty(tester, 'Hard · type the word');
    expect(find.text('Choose a category'), findsOneWidget);
    expect(find.text('Hard · type the word'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('category-All')));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
  });

  Future<void> startLocalBattle(WidgetTester tester,
      {required int players,
      String category = allSongsCategory,
      String difficultyLabel = 'Easy · multiple choice'}) async {
    final label =
        players == 2 ? 'Local head-to-head' : 'Local battle · 2–8 players';
    await tester.scrollUntilVisible(find.text(label), 120);
    await tester.ensureVisible(find.text(label));
    await tester.pump();
    await tester.tap(find.text(label));
    await tester.pump();
    expect(find.text('Choose difficulty'), findsOneWidget);
    await chooseDifficulty(tester, difficultyLabel);
    final picker = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Choose a category'), 80,
        scrollable: picker);
    expect(find.text('Choose a category'), findsOneWidget);
    if (players != 2) {
      await tester.scrollUntilVisible(
          find.byKey(ValueKey('players-$players')), -80,
          scrollable: picker);
      await tester.tap(find.byKey(ValueKey('players-$players')));
      await tester.pump();
    }
    await tester.scrollUntilVisible(
        find.byKey(ValueKey('category-$category')), 80,
        scrollable: picker);
    await tester.ensureVisible(find.byKey(ValueKey('category-$category')));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('category-$category')));
    await tester.pump();
    if (catalogGenreOrder.contains(category)) {
      await tester.tap(find.byKey(ValueKey('genre-all-$category')));
      await tester.pump();
    }
  }

  Future<void> finishBattleFeedback(WidgetTester tester) async {
    expect(find.byKey(const ValueKey('battle-feedback')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: battleFeedbackMs));
    await tester.pump();
  }

  Future<void> continueHandoff(WidgetTester tester) async {
    expect(find.text('Pass the phone'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('handoff-continue')));
    await tester.pump();
  }

  Future<void> continueElimination(WidgetTester tester) async {
    expect(find.text('OUT!'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('elimination-continue')));
    await tester.pump();
  }

  Future<void> answerEasyCorrectly(WidgetTester tester) async {
    final song = songOnScreen();
    await tester.tap(find.byKey(ValueKey('easy-choice-${song.answer}')));
    await tester.pump();
  }

  testWidgets('local battle setup can pick 2 to 8 players and edit names',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await tester.tap(find.text('Local head-to-head'));
    await tester.pump();
    expect(find.text('Choose difficulty'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('difficulty-easy')));
    await tester.pump();
    expect(find.text('Choose a category'), findsOneWidget);
    expect(find.byKey(const ValueKey('players-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('players-8')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-name-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-name-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-name-2')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('players-8')));
    await tester.pump();
    expect(find.text('Local battle · 8 players'), findsOneWidget);
    expect(find.byKey(const ValueKey('player-name-7')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('player-name-0')), 'Ada');
    await tester.enterText(find.byKey(const ValueKey('player-name-1')), 'Bea');
    await tester.enterText(find.byKey(const ValueKey('player-name-2')), 'Cy');
    await tester.enterText(find.byKey(const ValueKey('player-name-3')), 'Dee');
    await tester.enterText(find.byKey(const ValueKey('player-name-4')), 'Eve');
    await tester.enterText(find.byKey(const ValueKey('player-name-5')), 'Fay');
    await tester.enterText(find.byKey(const ValueKey('player-name-6')), 'Gus');
    await tester.enterText(find.byKey(const ValueKey('player-name-7')), 'Hal');
    await tester.tap(find.byKey(const ValueKey('category-All')));
    await tester.pump();
    expect(find.byKey(const ValueKey('battle-scoreboard')), findsOneWidget);
    expect(find.text('Ada · your turn · 45s'), findsOneWidget);
    expect(find.text('Ada'), findsWidgets);
    expect(find.text('Bea'), findsOneWidget);
    expect(find.text('Hal'), findsOneWidget);
    expect(find.text('♥♥♥'), findsNWidgets(8));
  });

  testWidgets('four-player local battle rotates turns and scores each player',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startLocalBattle(tester, players: 4);
    expect(find.text('Player 1 · your turn · 45s'), findsOneWidget);
    for (var turn = 0; turn < 4; turn++) {
      expect(find.text('Player ${turn + 1} · your turn · 45s'), findsOneWidget);
      await answerEasyCorrectly(tester);
      expect(find.text('Correct!'), findsOneWidget);
      expect(find.text('Pass the phone'), findsNothing);
      await finishBattleFeedback(tester);
      await continueHandoff(tester);
      expect(find.text('Player ${(turn + 1) % 4 + 1} · your turn · 45s'),
          findsOneWidget);
    }
    expect(find.text('100 pts'), findsOneWidget);
    expect(find.text('200 pts'), findsOneWidget);
    expect(find.text('300 pts'), findsOneWidget);
    expect(find.text('400 pts'), findsOneWidget);
    expect(find.text('♥♥♥'), findsNWidgets(4));
    final board =
        tester.getRect(find.byKey(const ValueKey('battle-scoreboard')));
    expect(board.left, greaterThanOrEqualTo(0));
    expect(board.right, lessThanOrEqualTo(390));
    for (var i = 0; i < 4; i++) {
      final chip = tester.getRect(find.byKey(ValueKey('scoreboard-player-$i')));
      expect(chip.left, greaterThanOrEqualTo(0));
      expect(chip.right, lessThanOrEqualTo(390));
    }
  });

  testWidgets('four-player hard mode still types the missing word',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startLocalBattle(tester,
        players: 4, difficultyLabel: 'Hard · type the word');
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
    final song = songOnScreen();
    await tester.enterText(find.byType(TextField), song.answer);
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(find.text('Correct!'), findsOneWidget);
    await finishBattleFeedback(tester);
    await continueHandoff(tester);
    expect(find.text('Player 2 · your turn · 45s'), findsOneWidget);
    expect(
        tester
            .widget<Container>(
                find.byKey(const ValueKey('scoreboard-player-0')))
            .child,
        isNotNull);
    expect(find.text('100 pts'), findsOneWidget);
  });

  testWidgets('four-player results rank the winner and elimination order',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startLocalBattle(tester, players: 4);
    Future<void> missThrice() async {
      for (var i = 0; i < 3; i++) {
        final song = songOnScreen();
        final miss = [
          for (final element in find
              .byWidgetPredicate((widget) =>
                  widget is FilledButton &&
                  widget.key is ValueKey<String> &&
                  (widget.key as ValueKey<String>)
                      .value
                      .startsWith('easy-choice-'))
              .evaluate())
            ((element.widget as FilledButton).child as Text).data!
        ].firstWhere((label) => label != song.answer);
        await tester.tap(find.byKey(ValueKey('easy-choice-$miss')));
        await tester.pump();
        expect(find.text('Wrong'), findsOneWidget);
        await finishBattleFeedback(tester);
      }
    }

    await missThrice();
    await continueElimination(tester);
    await continueHandoff(tester);
    expect(find.text('Player 2 · your turn · 45s'), findsOneWidget);
    expect(find.text('OUT'), findsOneWidget);
    await missThrice();
    await continueElimination(tester);
    await continueHandoff(tester);
    await missThrice();
    await continueElimination(tester);
    expect(find.byKey(const ValueKey('battle-result')), findsOneWidget);
    expect(find.text('Player 4 wins'), findsOneWidget);
    expect(find.byKey(const ValueKey('podium-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('podium-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('podium-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('podium-3')), findsOneWidget);
    expect(find.text('Play Again'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.text('Play Again'));
    await tester.pump();
    expect(find.text('Player 1 · your turn · 45s'), findsOneWidget);
    expect(find.byKey(const ValueKey('battle-scoreboard')), findsOneWidget);
  });

  testWidgets('correct feedback stays up before the local battle turn advances',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startLocalBattle(tester, players: 2);
    final song = songOnScreen();
    await tester.tap(find.byKey(ValueKey('easy-choice-${song.answer}')));
    await tester.pump();
    expect(find.byKey(const ValueKey('battle-feedback')), findsOneWidget);
    expect(find.text('Correct!'), findsOneWidget);
    expect(find.byKey(const ValueKey('battle-feedback-player')), findsOneWidget);
    expect(find.text('Player 1'), findsWidgets);
    expect(find.text('${song.title} — ${song.artist}'), findsOneWidget);
    expect(find.text('Pass the phone'), findsNothing);
    expect(find.text('Player 2 · your turn · 45s'), findsNothing);
    await tester.pump(const Duration(milliseconds: battleFeedbackMs - 1));
    expect(find.text('Correct!'), findsOneWidget);
    expect(find.text('Pass the phone'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('Correct!'), findsNothing);
    expect(find.text('Pass the phone'), findsOneWidget);
  });

  testWidgets('timeout costs a life and keeps the battle going',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startLocalBattle(tester, players: 4);
    expect(find.text('Player 1 · your turn · 45s'), findsOneWidget);
    for (var i = 0; i < 45; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Wrong'), findsOneWidget);
    await finishBattleFeedback(tester);
    await continueHandoff(tester);
    expect(find.text('Player 2 · your turn · 45s'), findsOneWidget);
    expect(find.text('♥♥♡'), findsOneWidget);
    expect(find.byKey(const ValueKey('battle-result')), findsNothing);
  });

  testWidgets('two-player local battle still starts quickly and rotates',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startLocalBattle(tester, players: 2);
    expect(find.text('Player 1 · your turn · 45s'), findsOneWidget);
    expect(find.byKey(const ValueKey('scoreboard-player-2')), findsNothing);
    await answerEasyCorrectly(tester);
    expect(find.byKey(const ValueKey('battle-feedback-correct')), findsOneWidget);
    expect(find.text('Player 1 · your turn · 45s'), findsOneWidget);
    await finishBattleFeedback(tester);
    await continueHandoff(tester);
    expect(find.text('Player 2 · your turn · 45s'), findsOneWidget);
    expect(find.text('100 pts'), findsOneWidget);
    expect(find.text('♥♥♥'), findsNWidgets(2));
  });

  testWidgets('eight-player scoreboard fits a compact iPhone and tracks lives',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await startLocalBattle(tester, players: 8);
    expect(find.text('Player 1 · your turn · 45s'), findsOneWidget);
    final board =
        tester.getRect(find.byKey(const ValueKey('battle-scoreboard')));
    expect(board.left, greaterThanOrEqualTo(0));
    expect(board.right, lessThanOrEqualTo(320));
    for (var i = 0; i < 8; i++) {
      final chip = tester.getRect(find.byKey(ValueKey('scoreboard-player-$i')));
      expect(chip.left, greaterThanOrEqualTo(0));
      expect(chip.right, lessThanOrEqualTo(320));
      expect(find.byKey(ValueKey('scoreboard-lives-$i')), findsOneWidget);
    }
    expect(find.text('♥♥♥'), findsNWidgets(8));
    final playScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.byType(Card), 80,
        scrollable: playScroll);
    final song = songOnScreen();
    await tester.scrollUntilVisible(
        find.byKey(ValueKey('easy-choice-${song.answer}')), 80,
        scrollable: playScroll);
    final miss = [
      for (final element in find
          .byWidgetPredicate((widget) =>
              widget is FilledButton &&
              widget.key is ValueKey<String> &&
              (widget.key as ValueKey<String>).value.startsWith('easy-choice-'))
          .evaluate())
        ((element.widget as FilledButton).child as Text).data!
    ].firstWhere((label) => label != song.answer);
    await tester.ensureVisible(find.byKey(ValueKey('easy-choice-$miss')));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('easy-choice-$miss')));
    await tester.pump();
    expect(find.text('Wrong'), findsOneWidget);
    await finishBattleFeedback(tester);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('scoreboard-lives-0')), -80,
        scrollable: playScroll);
    expect(find.text('♥♥♡'), findsOneWidget);
    expect(find.text('Player 1 · your turn · 45s'), findsOneWidget);
  });

  testWidgets('every mode asks for Easy or Hard before categories',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    for (final mode in [
      'Rush · 60 seconds',
      'Solo challenge',
      'Local head-to-head',
      'Local battle · 2–8 players',
      'Classic Hangman'
    ]) {
      await tester.tap(find.text(mode));
      await tester.pump();
      expect(find.text('Choose difficulty'), findsOneWidget);
      expect(find.byKey(const ValueKey('difficulty-easy')), findsOneWidget);
      expect(find.byKey(const ValueKey('difficulty-hard')), findsOneWidget);
      expect(find.text('Easy · multiple choice'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pump();
      expect(find.text('Know your music?'), findsOneWidget);
    }
  });

  testWidgets('genre picker reveals decade chips including 90s R&B',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    await tester.tap(find.text('Solo challenge'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('difficulty-easy')));
    await tester.pump();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('category-R&B')), 80);
    await tester.tap(find.byKey(const ValueKey('category-R&B')));
    await tester.pump();
    expect(find.byKey(const ValueKey('genre-decades-R&B')), findsOneWidget);
    expect(find.byKey(const ValueKey('genre-all-R&B')), findsOneWidget);
    expect(find.byKey(const ValueKey('genre-decade-R&B-90s')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('genre-decade-R&B-90s')));
    await tester.pump();
    final song = songOnScreen();
    expect(songInCategory(song, genreDecadeCategory('R&B', '90s')), isTrue);
    expect(find.byKey(ValueKey('easy-choice-${song.answer}')), findsOneWidget);
  });

  testWidgets('music toggle stays available from the home screen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPastSplash(tester);
    expect(find.byTooltip('Music on'), findsOneWidget);
    await tester.tap(find.byTooltip('Music on'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(GameMusic.instance.musicOn, isFalse);
    expect(find.byTooltip('Music off'), findsOneWidget);
    await tester.tap(find.byTooltip('Music off'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(GameMusic.instance.musicOn, isTrue);
  });
}
