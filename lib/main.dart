import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'artist_photos.dart';
import 'config.dart';
import 'engine.dart';
import 'instrumental_service.dart';
import 'music.dart';
import 'online.dart';
import 'profile.dart';
import 'profile_store.dart';
import 'daily.dart';

void main() => runApp(const MissingBeat());

class MissingBeat extends StatelessWidget {
  const MissingBeat({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Missing Beat',
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xff100b25),
          colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xffa855f7), brightness: Brightness.dark),
        ),
        home: const LaunchSplash(),
      );
}

class LaunchSplash extends StatefulWidget {
  const LaunchSplash({super.key});
  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash> {
  Timer? _timer;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 3000), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      child: _ready
          ? const Arena(key: ValueKey('home'))
          : Scaffold(
              key: const ValueKey('splash'),
              backgroundColor: const Color(0xff100b25),
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 280),
                          child: const Image(
                            image: AssetImage('assets/brand/wordmark.png'),
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'How well do you know song titles?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Color(0xffe6baff),
                            height: 1.35,
                            letterSpacing: 0.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class Arena extends StatefulWidget {
  const Arena({super.key});
  @override
  State<Arena> createState() => _ArenaState();
}

class _ArenaState extends State<Arena> with WidgetsBindingObserver {
  Game? game;
  Mode? pendingMode;
  Timer? timer;
  Timer? levelUpTimer;
  String category = allSongsCategory;
  Difficulty difficulty = Difficulty.easy;
  final answer = TextEditingController();
  bool saved = false;
  int shownLevel = 1;
  bool showLevelUp = false;
  bool newPersonalBest = false;
  int modeBest = 0;
  int overallBest = 0;
  int bestLevel = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GameMusic.instance.prepare();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    await ProfileStore.ensureLoaded();
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      GameMusic.instance.resume();
    } else {
      GameMusic.instance.pause();
    }
  }

  void chooseMode(Mode mode) {
    timer?.cancel();
    levelUpTimer?.cancel();
    setState(() {
      pendingMode = mode;
      game = null;
      showLevelUp = false;
    });
    GameMusic.instance.playMenu();
  }

  void start(Mode mode, String selectedCategory) {
    timer?.cancel();
    levelUpTimer?.cancel();
    answer.clear();
    saved = false;
    shownLevel = 1;
    showLevelUp = false;
    category = selectedCategory;
    final started =
        Game(mode, category: selectedCategory, difficulty: difficulty);
    GameMusic.instance.playQuestion(
      started.song,
      next: started.deck.length > 1 ? started.deck[1] : null,
      rush: mode == Mode.rush,
    );
    setState(() {
      pendingMode = null;
      newPersonalBest = false;
      game = started;
    });
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || game == null) return;
      final before = game!.ended;
      setState(() => game?.tick());
      _maybeLevelUp();
      if (!before && game!.ended) {
        _saveResult();
        GameMusic.instance.playMenu();
      } else if (!(game?.ended ?? true)) {
        _syncQuestionMusic();
      }
      if (game?.ended ?? true) timer?.cancel();
    });
  }

  void feel(bool ok) {
    if (!GameMusic.instance.sfxOn) return;
    HapticFeedback.mediumImpact();
    SystemSound.play(ok ? SystemSoundType.click : SystemSoundType.alert);
    GameMusic.instance.duck();
  }

  void _maybeLevelUp() {
    final current = game;
    if (current == null || current.level <= shownLevel) return;
    shownLevel = current.level;
    showLevelUp = true;
    levelUpTimer?.cancel();
    levelUpTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => showLevelUp = false);
    });
  }

  void _afterMove(bool ok) {
    feel(ok);
    _maybeLevelUp();
    if (game?.ended ?? false) {
      timer?.cancel();
      _saveResult();
      GameMusic.instance.playMenu();
    } else {
      _syncQuestionMusic();
    }
    setState(() {});
  }

  void _syncQuestionMusic() {
    final current = game;
    if (current == null || current.ended) {
      GameMusic.instance.playMenu();
      return;
    }
    final next = current.index + 1 < current.deck.length
        ? current.deck[current.index + 1]
        : null;
    InstrumentalService.prefetch(next);
    GameMusic.instance.playQuestion(
      current.song,
      next: next,
      rush: current.mode == Mode.rush,
    );
  }

  Future<void> _saveResult() async {
    if (saved || game == null) return;
    saved = true;
    final g = game!;
    final xp = g.mode == Mode.duel
        ? (g.scores[0] > g.scores[1] ? g.scores[0] : g.scores[1])
        : g.scores[0];
    final detail = g.mode == Mode.duel
        ? '${g.scores[0]} / ${g.scores[1]}'
        : '${g.scores[0]} pts';
    final recorded = await ProfileStore.record(
      switch (g.mode) {
        Mode.solo => 'Solo',
        Mode.duel => 'Local battle',
        Mode.hangman => 'Hangman',
        Mode.rush => 'Rush'
      },
      detail,
      xp,
      streak: g.streak,
      correct: g.hits,
      attempts: g.attempts,
      level: g.level,
    );
    if (!mounted) return;
    setState(() {
      newPersonalBest = recorded.newPersonalBest;
      modeBest = recorded.modeBest;
      overallBest = recorded.overallBest;
      bestLevel = recorded.bestLevel;
    });
  }

  void home() {
    timer?.cancel();
    levelUpTimer?.cancel();
    setState(() {
      game = null;
      pendingMode = null;
      showLevelUp = false;
      newPersonalBest = false;
    });
    GameMusic.instance.playMenu();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    levelUpTimer?.cancel();
    answer.dispose();
    super.dispose();
  }

  String _modeTitle(Mode mode) => switch (mode) {
        Mode.solo => 'Solo challenge',
        Mode.duel => 'Local head-to-head',
        Mode.hangman => 'Classic Hangman',
        Mode.rush => 'Rush · 60 seconds',
      };

  @override
  Widget build(BuildContext context) {
    final g = game;
    final picking = pendingMode != null && g == null;
    final playing = g != null && !g.ended;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (game != null && !game!.ended) {
          GameMusic.instance.play(rush: game!.mode == Mode.rush);
        } else {
          GameMusic.instance.playMenu();
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: playing,
        appBar: AppBar(
          backgroundColor: playing ? Colors.transparent : null,
          elevation: playing ? 0 : null,
          title: const Text('MISSING BEAT ♫'),
          actions: [
            IconButton(
              tooltip: GameMusic.instance.sfxOn ? 'Effects on' : 'Effects off',
              onPressed: () async {
                final pending = GameMusic.instance.toggleSfx();
                if (mounted) setState(() {});
                await pending;
              },
              icon: Icon(GameMusic.instance.sfxOn
                  ? Icons.graphic_eq
                  : Icons.volume_off),
            ),
            IconButton(
              tooltip: GameMusic.instance.musicOn ? 'Music on' : 'Music off',
              onPressed: () async {
                final pending = GameMusic.instance
                    .toggleMusic(rush: game?.mode == Mode.rush);
                if (mounted) setState(() {});
                await pending;
                if (mounted) setState(() {});
              },
              icon: Icon(GameMusic.instance.musicOn
                  ? Icons.queue_music
                  : Icons.music_off),
            ),
          ],
          leading: g == null && pendingMode == null
              ? null
              : IconButton(onPressed: home, icon: const Icon(Icons.home)),
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (playing)
              ArtistBackdrop(
                artist: g.song.artist,
                nextArtist: g.index + 1 < g.deck.length
                    ? g.deck[g.index + 1].artist
                    : null,
              ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: 560, maxHeight: constraints.maxHeight),
                    child: Stack(
                      children: [
                        ListView(
                          key: ValueKey(g == null
                              ? (picking ? 'pick-${pendingMode!.name}' : 'home')
                              : (g.ended ? 'over' : 'play')),
                          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                          children: g == null
                              ? (picking
                                  ? _categoryPicker(pendingMode!)
                                  : _home())
                              : g.ended
                                  ? _gameOver(g)
                                  : _play(g),
                        ),
                        if (showLevelUp)
                          const IgnorePointer(
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Material(
                                  color: Color(0xffc026d3),
                                  borderRadius:
                                      BorderRadius.all(Radius.circular(20)),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    child: Text('Level Up!',
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _home() {
    final profile = ProfileStore.active;
    final named = profile.hasName;
    return [
      Material(
        color: const Color(0xff2a1b4d),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: const ValueKey('profile-pill'),
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            await showProfileSheet(context);
            if (mounted) setState(() {});
          },
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                14,
                MediaQuery.sizeOf(context).height < 700 ? 8 : 12,
                14,
                MediaQuery.sizeOf(context).height < 700 ? 8 : 12),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xffc026d3),
                  child: Text(
                    named ? profile.displayName[0].toUpperCase() : '?',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        named
                            ? 'Playing as ${profile.displayName}'
                            : 'Set your name',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        named
                            ? 'Best ${profile.bestScore} · Level ${profile.bestLevel}'
                            : 'Tap to save your high scores on this phone',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xffe6baff)),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Image.asset('assets/brand/wordmark.png',
          height: MediaQuery.sizeOf(context).height < 700 ? 64 : 84,
          fit: BoxFit.contain),
      const SizedBox(height: 12),
      const Text('Know your music?',
          style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
      const Text('Find the missing word. Beat the clock.'),
      const Text('iPhone silent switch can mute the music.',
          style: TextStyle(fontSize: 13)),
      const SizedBox(height: 24),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: FilledButton(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              backgroundColor: const Color(0xffc026d3)),
          onPressed: () => chooseMode(Mode.rush),
          child: const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Rush · 60 seconds',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        ),
      ),
      for (final m in [Mode.solo, Mode.duel, Mode.hangman])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: FilledButton(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => chooseMode(m),
            child: Padding(
                padding: const EdgeInsets.all(12), child: Text(_modeTitle(m))),
          ),
        ),
      _difficultySelector(),
      FilledButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const DailyPage())),
          child: const Text('Daily challenge')),
      OutlinedButton(
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const ProfilePage())),
        child: Text(gameApiEnabled
            ? 'Profile & leaderboard'
            : 'Profile · saved on this iPhone'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => gameApiEnabled
              ? const OnlineArena()
              : const ComingSoon(
                  title: 'Online battle',
                  body:
                      'Ranked matches and online rooms are coming soon. Solo, local battle, hangman, and the daily challenge work on this iPhone.',
                ),
        )),
        child: Text(
            gameApiEnabled ? 'Online battle' : 'Online battle · coming soon'),
      ),
    ];
  }

  Widget _difficultySelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('Difficulty',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        DropdownButton<Difficulty>(
          key: const ValueKey('difficulty'),
          value: difficulty,
          isExpanded: true,
          items: const [
            DropdownMenuItem(
                value: Difficulty.easy, child: Text('Easy · multiple choice')),
            DropdownMenuItem(
                value: Difficulty.hard, child: Text('Hard · type the word')),
          ],
          onChanged: (v) => setState(() => difficulty = v!),
        ),
      ],
    );
  }

  List<Widget> _categoryPicker(Mode mode) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.height < 700 || size.width < 360;
    return [
      Text(_modeTitle(mode),
          style: TextStyle(
              fontSize: compact ? 24 : 28, fontWeight: FontWeight.bold)),
      SizedBox(height: compact ? 4 : 8),
      Text('Choose a category', style: TextStyle(fontSize: compact ? 18 : 20)),
      SizedBox(height: compact ? 8 : 12),
      _difficultySelector(),
      SizedBox(height: compact ? 8 : 12),
      ..._categorySection(
        title: 'All & Eras',
        categories: [
          allSongsCategory,
          ...playableCategories()
              .where((value) => catalogEraOrder.contains(value)),
        ],
        compact: compact,
        mode: mode,
      ),
      SizedBox(height: compact ? 8 : 12),
      ..._categorySection(
        title: 'Genres & Moods',
        categories: playableCategories()
            .where((value) => catalogGenreOrder.contains(value))
            .toList(),
        compact: compact,
        mode: mode,
      ),
      TextButton(onPressed: home, child: const Text('Back')),
    ];
  }

  List<Widget> _categorySection({
    required String title,
    required List<String> categories,
    required bool compact,
    required Mode mode,
  }) {
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          style: TextStyle(
            fontSize: compact ? 14 : 16,
            fontWeight: FontWeight.w800,
            color: const Color(0xffe6baff),
          ),
        ),
      ),
      SizedBox(height: compact ? 4 : 6),
      for (final value in categories)
        Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? 4 : 6),
          child: FilledButton(
            key: ValueKey('category-$value'),
            style: FilledButton.styleFrom(
              minimumSize: Size.fromHeight(compact ? 48 : 52),
              backgroundColor:
                  value == allSongsCategory ? const Color(0xffc026d3) : null,
            ),
            onPressed: () => start(mode, value),
            child: Text(
                '${categoryLabel(value)} · ${songCountFor(value)} songs',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: compact ? 16 : 18, fontWeight: FontWeight.w700)),
          ),
        ),
    ];
  }

  List<Widget> _gameOver(Game g) {
    final hangmanLoss = g.mode == Mode.hangman && g.missedSong != null;
    return [
      Text(hangmanLoss ? 'Game Over' : g.result,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: hangmanLoss ? 36 : 32,
              fontWeight: hangmanLoss ? FontWeight.w800 : FontWeight.w400)),
      if (hangmanLoss) ...[
        const SizedBox(height: 8),
        const Text('You ran out of lives',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, color: Color(0xffe6baff))),
      ],
      Text(
          'Score: ${g.scores[0]}${g.mode == Mode.duel ? ' / ${g.scores[1]}' : ''}'),
      Text('Level ${g.level}',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
      if (g.missedSong != null) ...[
        const SizedBox(height: 8),
        Text(
          'The answer was: ${g.missedSong!.title} — ${g.missedSong!.artist}',
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Color(0xffe6baff)),
        ),
      ],
      if (newPersonalBest) ...[
        const SizedBox(height: 8),
        const Text('New Personal Best!',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Color(0xfff0abfc))),
      ],
      Text(
        'Your best: $modeBest · Overall $overallBest · Level $bestLevel',
        textAlign: TextAlign.center,
      ),
      FilledButton(
          onPressed: hangmanLoss
              ? () => start(g.mode, category)
              : () => chooseMode(g.mode),
          child: Text(hangmanLoss ? 'Play Again' : 'Play again')),
      TextButton(
          onPressed: home, child: Text(hangmanLoss ? 'Home' : 'Main menu')),
    ];
  }

  List<Widget> _play(Game g) => [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(g.mode == Mode.duel
                ? 'Player ${g.active + 1}'
                : 'Score ${g.scores[0]}'),
            Text(
                g.mode == Mode.hangman
                    ? 'Lives ${6 - g.misses}'
                    : '${g.clocks[g.active]}s',
                style: const TextStyle(fontSize: 28)),
          ],
        ),
        if (g.mode == Mode.duel)
          Text('P1: ${g.clocks[0]}s • P2: ${g.clocks[1]}s'),
        Text('Level ${g.level}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text('Streak ${g.streak}'),
        const SizedBox(height: 8),
        Card(
          key: ValueKey(
              'current-song-${g.song.artist}|${g.song.clue}|${g.song.answer}'),
          color: const Color(0xcc1a1233),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(category == allSongsCategory
                    ? g.song.category
                    : categoryLabel(category)),
                const SizedBox(height: 8),
                Text(g.song.clue,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.bold)),
                Text(g.mask,
                    style: const TextStyle(
                        fontSize: 22, color: Colors.purpleAccent)),
                Text(g.song.artist),
              ],
            ),
          ),
        ),
        if (g.message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xcc1a1233),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(g.message, textAlign: TextAlign.center),
              ),
            ),
          ),
        const SizedBox(height: 8),
        if (g.difficulty == Difficulty.easy && g.mode != Mode.hangman)
          Wrap(
            key: ValueKey(
                'easy-choices-${g.index}-${g.song.artist}|${g.song.clue}|${g.song.answer}'),
            spacing: 8,
            runSpacing: 8,
            children: g
                .choices()
                .map((choice) => FilledButton(
                      key: ValueKey('easy-choice-$choice'),
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(44, 48)),
                      onPressed: () {
                        final ok = g.submit(choice);
                        _afterMove(ok);
                      },
                      child: Text(choice),
                    ))
                .toList(),
          )
        else if (g.mode != Mode.hangman)
          TextField(
            controller: answer,
            decoration: const InputDecoration(
                labelText: 'Missing word', border: OutlineInputBorder()),
            onSubmitted: (v) {
              final ok = g.submit(v);
              answer.clear();
              _afterMove(ok);
            },
          ),
        if (g.difficulty == Difficulty.hard && g.mode != Mode.hangman)
          FilledButton(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () {
              final ok = g.submit(answer.text);
              answer.clear();
              _afterMove(ok);
            },
            child: const Text('Submit'),
          ),
        LetterKeys(
          guessed: (c) => g.guessed.contains(c),
          onLetter: (c) {
            g.letter(c);
            _afterMove(g.message.startsWith('Correct'));
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
                onPressed: g.hints == 0 || g.mode == Mode.duel
                    ? null
                    : () {
                        g.hint();
                        _afterMove(g.message.startsWith('Correct'));
                      },
                child: Text('Hint (${g.hints})'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
                onPressed: () {
                  g.pass();
                  _afterMove(false);
                },
                child: const Text('Pass'),
              ),
            ),
          ],
        ),
        if (g.message.startsWith('Correct'))
          const Text('♫ ♪ ♫',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, color: Color(0xffe6baff))),
      ];
}

class LetterKeys extends StatelessWidget {
  static const rows = [
    ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
    ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
    ['Z', 'X', 'C', 'V', 'B', 'N', 'M'],
  ];
  final bool Function(String letter) guessed;
  final void Function(String letter) onLetter;
  const LetterKeys({super.key, required this.guessed, required this.onLetter});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 4.0;
      const columns = 10;
      final keyWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
      final compact = MediaQuery.sizeOf(context).height <= 640;
      final keyHeight = compact ? 46.0 : 52.0;
      final fontSize = keyWidth < 30 ? 16.0 : (keyHeight >= 50 ? 20.0 : 18.0);
      Widget key(String letter) {
        return SizedBox(
          width: keyWidth,
          height: keyHeight,
          child: OutlinedButton(
            key: ValueKey('letter-$letter'),
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size(keyWidth, keyHeight),
              maximumSize: Size(keyWidth, keyHeight),
              fixedSize: Size(keyWidth, keyHeight),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: const Color(0xcc1a1233),
              textStyle:
                  TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700),
            ),
            onPressed: guessed(letter) ? null : () => onLetter(letter),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(letter)),
          ),
        );
      }

      return Column(
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: gap),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < rows[r].length; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  key(rows[r][i]),
                ],
              ],
            ),
          ],
        ],
      );
    });
  }
}
