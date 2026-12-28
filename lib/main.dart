import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'artist_photos.dart';
import 'config.dart';
import 'engine.dart';
import 'instrumental_service.dart';
import 'music.dart';
import 'online.dart';
import 'party.dart';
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
  Timer? battleFeedbackTimer;
  String category = allSongsCategory;
  Difficulty difficulty = Difficulty.easy;
  final answer = TextEditingController();
  late final List<TextEditingController> playerNameControllers;
  bool saved = false;
  int shownLevel = 1;
  bool showLevelUp = false;
  bool newPersonalBest = false;
  int modeBest = 0;
  int overallBest = 0;
  int bestLevel = 1;
  int pendingPlayers = 2;
  int battlePlayers = 2;
  int lastBattleActive = 0;
  bool awaitingHandoff = false;
  bool showingElimination = false;
  bool showingBattleFeedback = false;
  bool pickingDifficulty = false;
  String? expandedGenre;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    playerNameControllers = [
      for (var i = 0; i < localBattleMaxPlayers; i++)
        TextEditingController(text: defaultPlayerName(i))
    ];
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

  void chooseMode(Mode mode, {int players = 2}) {
    timer?.cancel();
    levelUpTimer?.cancel();
    battleFeedbackTimer?.cancel();
    setState(() {
      pendingMode = mode;
      pendingPlayers = mode == Mode.duel ? clampLocalBattlePlayers(players) : 2;
      pickingDifficulty = true;
      expandedGenre = null;
      difficulty = Difficulty.easy;
      game = null;
      showLevelUp = false;
      awaitingHandoff = false;
      showingElimination = false;
      showingBattleFeedback = false;
    });
    GameMusic.instance.playMenu();
  }

  List<String> _battleNames(int count) => [
        for (var i = 0; i < count; i++) playerNameControllers[i].text,
      ];

  void start(Mode mode, String selectedCategory) {
    timer?.cancel();
    levelUpTimer?.cancel();
    answer.clear();
    saved = false;
    shownLevel = 1;
    showLevelUp = false;
    awaitingHandoff = false;
    showingElimination = false;
    showingBattleFeedback = false;
    battleFeedbackTimer?.cancel();
    lastBattleActive = 0;
    category = selectedCategory;
    battlePlayers =
        mode == Mode.duel ? clampLocalBattlePlayers(pendingPlayers) : 2;
    final started = Game(mode,
        category: selectedCategory,
        difficulty: difficulty,
        playerCount: battlePlayers,
        playerNames: _battleNames(battlePlayers));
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
      if (!mounted ||
          game == null ||
          awaitingHandoff ||
          showingElimination ||
          showingBattleFeedback) {
        return;
      }
      final before = game!.ended;
      game!.tick();
      _maybeLevelUp();
      _afterBattleClock();
      setState(() {});
      if (!before && game!.ended && !showingElimination) {
        _saveResult();
        GameMusic.instance.playMenu();
      } else if (!(game?.ended ?? true)) {
        _syncQuestionMusic();
      }
      if ((game?.ended ?? true) && !showingElimination) timer?.cancel();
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
    _queueBattleOverlays();
    if (showingBattleFeedback) {
      setState(() {});
      return;
    }
    if ((game?.ended ?? false) && !showingElimination) {
      timer?.cancel();
      awaitingHandoff = false;
      _saveResult();
      GameMusic.instance.playMenu();
    } else if (!(game?.ended ?? true)) {
      _syncQuestionMusic();
    }
    lastBattleActive = game?.active ?? 0;
    setState(() {});
  }

  void _afterBattleClock() {
    final current = game;
    if (current == null || !current.isLocalBattle) return;
    _queueBattleOverlays();
    lastBattleActive = current.active;
  }

  void _queueBattleOverlays() {
    final current = game;
    if (current == null || !current.isLocalBattle) return;
    if (current.battleFeedback != null) {
      showingBattleFeedback = true;
      awaitingHandoff = false;
      battleFeedbackTimer?.cancel();
      battleFeedbackTimer = Timer(const Duration(milliseconds: battleFeedbackMs), () {
        if (!mounted || game == null) return;
        game!.completeBattleFeedback();
        showingBattleFeedback = false;
        _queueBattleOverlays();
        if ((game?.ended ?? false) && !showingElimination) {
          timer?.cancel();
          awaitingHandoff = false;
          _saveResult();
          GameMusic.instance.playMenu();
        } else if (!(game?.ended ?? true) && !showingElimination) {
          _syncQuestionMusic();
        }
        lastBattleActive = game?.active ?? 0;
        setState(() {});
      });
      return;
    }
    if (current.justEliminated != null) {
      showingElimination = true;
      awaitingHandoff = false;
      return;
    }
    if (!current.ended && current.active != lastBattleActive) {
      awaitingHandoff = true;
    }
  }

  void acceptHandoff() {
    if (!awaitingHandoff) return;
    setState(() => awaitingHandoff = false);
  }

  void acceptElimination() {
    if (!showingElimination) return;
    final current = game;
    current?.clearEliminationNotice();
    showingElimination = false;
    if (current?.ended ?? false) {
      timer?.cancel();
      awaitingHandoff = false;
      _saveResult();
      GameMusic.instance.playMenu();
    } else if (current != null) {
      awaitingHandoff = true;
      lastBattleActive = current.active;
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
        ? g.scores.reduce((best, score) => score > best ? score : best)
        : g.scores[0];
    final detail =
        g.mode == Mode.duel ? g.scores.join(' / ') : '${g.scores[0]} pts';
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
    battleFeedbackTimer?.cancel();
    setState(() {
      game = null;
      pendingMode = null;
      pickingDifficulty = false;
      expandedGenre = null;
      showLevelUp = false;
      newPersonalBest = false;
      awaitingHandoff = false;
      showingElimination = false;
      showingBattleFeedback = false;
    });
    GameMusic.instance.playMenu();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    levelUpTimer?.cancel();
    battleFeedbackTimer?.cancel();
    answer.dispose();
    for (final controller in playerNameControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  String _modeTitle(Mode mode) => switch (mode) {
        Mode.solo => 'Solo challenge',
        Mode.duel => pendingPlayers == 2
            ? 'Local head-to-head'
            : 'Local battle · $pendingPlayers players',
        Mode.hangman => 'Classic Hangman',
        Mode.rush => 'Rush · 60 seconds',
      };

  @override
  Widget build(BuildContext context) {
    final g = game;
    final picking = pendingMode != null && g == null;
    final playing =
        g != null && (!g.ended || showingElimination || showingBattleFeedback);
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
                              ? (picking
                                  ? 'pick-${pendingMode!.name}-$pendingPlayers-${pickingDifficulty ? 'diff' : 'cat'}'
                                  : 'home')
                              : (g.ended ? 'over' : 'play')),
                          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                          children: g == null
                              ? (picking
                                  ? (pickingDifficulty
                                      ? _difficultyPicker(pendingMode!)
                                      : _categoryPicker(pendingMode!))
                                  : _home())
                              : g.ended && !showingElimination
                                  ? _gameOver(g)
                                  : g.ended
                                      ? _eliminationHold(g)
                                      : _play(g),
                        ),
                        if (showingBattleFeedback && g != null)
                          Positioned.fill(
                            child: _battleFeedbackOverlay(g),
                          ),
                        if (showingElimination && g != null)
                          Positioned.fill(
                            child: ColoredBox(
                              color: const Color(0xee100b25),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text('OUT!',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 42,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xfff0abfc))),
                                      const SizedBox(height: 8),
                                      Text(
                                        '${g.playerName(g.justEliminated)} is out of lives',
                                        key: const ValueKey(
                                            'elimination-player'),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800),
                                      ),
                                      const SizedBox(height: 8),
                                      const Text(
                                        'The beat goes on without them.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            fontSize: 16,
                                            color: Color(0xffe6baff)),
                                      ),
                                      const SizedBox(height: 16),
                                      FilledButton(
                                        key: const ValueKey(
                                            'elimination-continue'),
                                        style: FilledButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(52),
                                            backgroundColor:
                                                const Color(0xffc026d3)),
                                        onPressed: acceptElimination,
                                        child: const Text('Continue'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (awaitingHandoff &&
                            g != null &&
                            !g.ended &&
                            !showingElimination &&
                            !showingBattleFeedback)
                          Positioned.fill(
                            child: ColoredBox(
                              color: const Color(0xee100b25),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text('Pass the phone',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 28,
                                              fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 8),
                                      Text(
                                        '${g.playerName()} · your turn',
                                        key: const ValueKey('handoff-player'),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            fontSize: 20,
                                            color: Color(0xffe6baff)),
                                      ),
                                      const SizedBox(height: 16),
                                      FilledButton(
                                        key: const ValueKey('handoff-continue'),
                                        style: FilledButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(52),
                                            backgroundColor:
                                                const Color(0xffc026d3)),
                                        onPressed: acceptHandoff,
                                        child: const Text('Continue'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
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
      for (final m in [Mode.solo, Mode.duel])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: FilledButton(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => chooseMode(m),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                    m == Mode.duel ? 'Local head-to-head' : _modeTitle(m))),
          ),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: FilledButton(
          key: const ValueKey('local-battle-party'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: const Color(0xff7c3aed)),
          onPressed: () => chooseMode(Mode.duel, players: 4),
          child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Local battle · 2–8 players')),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: FilledButton(
          key: const ValueKey('party-room-entry'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: const Color(0xffdb2777)),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => gameApiEnabled
                ? const PartyRoomPage()
                : const ComingSoon(
                    title: 'Party Room',
                    body:
                        'Party Room lets up to 20 phones join the same battle. Solo, local battle, hangman, and the daily challenge work on this iPhone.',
                  ),
          )),
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(gameApiEnabled
                  ? 'Party Room · up to 20 phones'
                  : 'Party Room · coming soon')),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => chooseMode(Mode.hangman),
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_modeTitle(Mode.hangman))),
        ),
      ),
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
                      'Ranked matches and online rooms are coming soon. Solo, local battle for 2 to 8 players, hangman, and the daily challenge work on this iPhone.',
                ),
        )),
        child: Text(
            gameApiEnabled ? 'Online battle' : 'Online battle · coming soon'),
      ),
    ];
  }

  void confirmDifficulty(Difficulty value) {
    setState(() {
      difficulty = value;
      pickingDifficulty = false;
    });
  }

  List<Widget> _difficultyPicker(Mode mode) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.height < 700 || size.width < 360;
    return [
      Text(_modeTitle(mode),
          style: TextStyle(
              fontSize: compact ? 24 : 28, fontWeight: FontWeight.bold)),
      SizedBox(height: compact ? 8 : 12),
      const Text('Choose difficulty',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      const Text('Easy is the quick default. Hard asks you to type the word.'),
      SizedBox(height: compact ? 12 : 16),
      FilledButton(
        key: const ValueKey('difficulty-easy'),
        style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: const Color(0xffc026d3)),
        onPressed: () => confirmDifficulty(Difficulty.easy),
        child: const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Easy · multiple choice',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        key: const ValueKey('difficulty-hard'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: () => confirmDifficulty(Difficulty.hard),
        child: const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Hard · type the word',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
      ),
      TextButton(onPressed: home, child: const Text('Back')),
    ];
  }

  List<Widget> _categoryPicker(Mode mode) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.height < 700 || size.width < 360;
    return [
      Text(_modeTitle(mode),
          style: TextStyle(
              fontSize: compact ? 24 : 28, fontWeight: FontWeight.bold)),
      SizedBox(height: compact ? 4 : 8),
      Text(
        difficulty == Difficulty.hard
            ? 'Hard · type the word'
            : 'Easy · multiple choice',
        key: const ValueKey('chosen-difficulty'),
        style: const TextStyle(color: Color(0xffe6baff)),
      ),
      SizedBox(height: compact ? 4 : 8),
      if (mode == Mode.duel) ..._localBattleSetup(compact),
      Text('Choose a category', style: TextStyle(fontSize: compact ? 18 : 20)),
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
      ..._genreSection(compact: compact, mode: mode),
      TextButton(
          onPressed: () => setState(() => pickingDifficulty = true),
          child: const Text('Back')),
    ];
  }

  List<Widget> _genreSection({required bool compact, required Mode mode}) {
    final genres = playableCategories()
        .where((value) => catalogGenreOrder.contains(value))
        .toList();
    return [
      const Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Genres & Moods',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Color(0xffe6baff),
          ),
        ),
      ),
      SizedBox(height: compact ? 4 : 6),
      for (final genre in genres) ...[
        Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? 4 : 6),
          child: FilledButton(
            key: ValueKey('category-$genre'),
            style: FilledButton.styleFrom(
              minimumSize: Size.fromHeight(compact ? 48 : 52),
              backgroundColor:
                  expandedGenre == genre ? const Color(0xff7c3aed) : null,
            ),
            onPressed: () => setState(() {
              expandedGenre = expandedGenre == genre ? null : genre;
            }),
            child: Text(
                '${categoryLabel(genre)} · ${songCountFor(genre)} songs',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: compact ? 16 : 18, fontWeight: FontWeight.w700)),
          ),
        ),
        if (expandedGenre == genre) _genreDecadeStrip(genre, mode, compact),
      ],
    ];
  }

  Widget _genreDecadeStrip(String genre, Mode mode, bool compact) {
    final decades = playableGenreDecades(genre);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        key: ValueKey('genre-decades-$genre'),
        spacing: 8,
        runSpacing: 8,
        children: [
          _decadeChip(
            key: ValueKey('genre-all-$genre'),
            label: 'All ${genreShortLabel(genre)} · ${songCountFor(genre)}',
            onPressed: () => start(mode, genre),
            compact: compact,
            primary: true,
          ),
          for (final decade in decades)
            _decadeChip(
              key: ValueKey('genre-decade-$genre-$decade'),
              label:
                  '$decade · ${songCountFor(genreDecadeCategory(genre, decade))}',
              onPressed: () => start(mode, genreDecadeCategory(genre, decade)),
              compact: compact,
            ),
        ],
      ),
    );
  }

  Widget _decadeChip({
    required Key key,
    required String label,
    required VoidCallback onPressed,
    required bool compact,
    bool primary = false,
  }) {
    return FilledButton(
      key: key,
      style: FilledButton.styleFrom(
        minimumSize: Size(compact ? 72 : 84, 44),
        backgroundColor: primary ? const Color(0xffc026d3) : null,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      onPressed: onPressed,
      child: Text(label,
          style: TextStyle(
              fontSize: compact ? 13 : 14, fontWeight: FontWeight.w700)),
    );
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

  List<Widget> _localBattleSetup(bool compact) {
    return [
      const Align(
        alignment: Alignment.centerLeft,
        child: Text('Players', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var count = localBattleMinPlayers;
              count <= localBattleMaxPlayers;
              count++)
            pendingPlayers == count
                ? FilledButton(
                    key: ValueKey('players-$count'),
                    style: FilledButton.styleFrom(
                        minimumSize: Size(compact ? 52 : 58, 44),
                        backgroundColor: const Color(0xffc026d3),
                        padding: const EdgeInsets.symmetric(horizontal: 10)),
                    onPressed: () => setState(() => pendingPlayers = count),
                    child: Text('$count'),
                  )
                : OutlinedButton(
                    key: ValueKey('players-$count'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: Size(compact ? 52 : 58, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10)),
                    onPressed: () => setState(() => pendingPlayers = count),
                    child: Text('$count'),
                  ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        pendingPlayers == 2
            ? 'Quick 2-player battle · 3 lives each'
            : '$pendingPlayers players · 3 lives each · last one standing wins',
        style: const TextStyle(color: Color(0xffe6baff), fontSize: 13),
      ),
      SizedBox(height: compact ? 8 : 12),
      for (var row = 0; row < (pendingPlayers / 2).ceil(); row++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              for (var col = 0; col < 2; col++) ...[
                if (col == 1) const SizedBox(width: 8),
                Expanded(
                  child: row * 2 + col < pendingPlayers
                      ? TextField(
                          key: ValueKey('player-name-${row * 2 + col}'),
                          controller: playerNameControllers[row * 2 + col],
                          textInputAction: row * 2 + col == pendingPlayers - 1
                              ? TextInputAction.done
                              : TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: defaultPlayerName(row * 2 + col),
                            border: const OutlineInputBorder(),
                            isDense: compact,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      SizedBox(height: compact ? 4 : 8),
    ];
  }

  Widget _battleFeedbackOverlay(Game g) {
    final correct = g.battleFeedback == 'correct';
    final song = g.battleFeedbackSong ?? g.song;
    final name = g.playerName(g.battleFeedbackPlayer);
    return ColoredBox(
      key: const ValueKey('battle-feedback'),
      color: const Color(0xee100b25),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                correct ? Icons.check_circle : Icons.cancel,
                key: ValueKey(correct ? 'battle-feedback-correct' : 'battle-feedback-wrong'),
                size: 84,
                color: correct ? const Color(0xff4ade80) : const Color(0xfffb7185),
              ),
              const SizedBox(height: 12),
              Text(
                correct ? 'Correct!' : 'Wrong',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w900,
                  color: correct ? const Color(0xff4ade80) : const Color(0xfffb7185),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                name,
                key: const ValueKey('battle-feedback-player'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                correct
                    ? '${song.title} — ${song.artist}'
                    : g.message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, color: Color(0xffe6baff)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _battleScoreboard(Game g) {
    final compact = MediaQuery.sizeOf(context).height < 700 ||
        MediaQuery.sizeOf(context).width < 360 ||
        g.playerCount > 4;
    return Column(
      key: const ValueKey('battle-scoreboard'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${g.playerName()} · your turn · ${g.clocks[g.active]}s',
          key: const ValueKey('active-player'),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: compact ? 16 : 20, fontWeight: FontWeight.w800),
        ),
        SizedBox(height: compact ? 6 : 8),
        for (var row = 0; row < (g.playerCount / 2).ceil(); row++)
          Padding(
            padding: EdgeInsets.only(bottom: compact ? 4 : 6),
            child: Row(
              children: [
                for (var col = 0; col < 2; col++) ...[
                  if (col == 1) SizedBox(width: compact ? 4 : 6),
                  Expanded(
                    child: row * 2 + col < g.playerCount
                        ? _playerScoreChip(g, row * 2 + col, compact)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _playerScoreChip(Game g, int index, bool compact) {
    final active = g.active == index && !g.isEliminated(index);
    final out = g.isEliminated(index);
    return Opacity(
      opacity: out ? 0.55 : 1,
      child: Container(
        key: ValueKey('scoreboard-player-$index'),
        padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 8, vertical: compact ? 5 : 8),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xffc026d3)
              : out
                  ? const Color(0x99110c22)
                  : const Color(0xcc1a1233),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: active
                  ? const Color(0xfff0abfc)
                  : out
                      ? const Color(0xff3f3358)
                      : const Color(0xff64498b)),
        ),
        child: Column(
          children: [
            Text(
              g.playerNames[index],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 12 : 14,
                  decoration: out ? TextDecoration.lineThrough : null),
            ),
            Text(
              out ? 'OUT' : battleLivesLabel(g.lives[index]),
              key: ValueKey('scoreboard-lives-$index'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: compact ? 12 : 14,
                  fontWeight: FontWeight.w800,
                  color: out ? const Color(0xfff0abfc) : Colors.white),
            ),
            Text('${g.scores[index]} pts',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 11 : 12)),
          ],
        ),
      ),
    );
  }

  List<Widget> _eliminationHold(Game g) => [
        _battleScoreboard(g),
        const SizedBox(height: 16),
        const Text('OUT!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
      ];

  String _placeLabel(BattleStanding row, List<BattleStanding> standings) {
    final tied =
        standings.where((other) => other.place == row.place).length > 1;
    final suffix = switch (row.place) {
      1 => '1st',
      2 => '2nd',
      3 => '3rd',
      _ => '${row.place}th',
    };
    return tied ? '$suffix · tie' : suffix;
  }

  List<Widget> _battleResults(Game g) {
    return [
      Text(g.result,
          key: const ValueKey('battle-result'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      for (final row in g.standings)
        Container(
          key: ValueKey('podium-${row.index}'),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: row.place == 1
                ? const Color(0xffc026d3)
                : const Color(0xcc1a1233),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                child: Text(_placeLabel(row, g.standings),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              Expanded(
                child: Text(row.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Text(row.eliminated
                  ? 'OUT · ${row.score} pts'
                  : '${battleLivesLabel(row.lives)} · ${row.score} pts'),
            ],
          ),
        ),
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
      FilledButton(
          onPressed: () {
            pendingPlayers = g.playerCount;
            start(g.mode, category);
          },
          child: const Text('Play Again')),
      TextButton(onPressed: home, child: const Text('Home')),
    ];
  }

  List<Widget> _gameOver(Game g) {
    if (g.isLocalBattle) return _battleResults(g);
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
      Text('Score: ${g.scores[0]}'),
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
        if (g.isLocalBattle)
          _battleScoreboard(g)
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Score ${g.scores[0]}'),
              Text(
                  g.mode == Mode.hangman
                      ? 'Lives ${6 - g.misses}'
                      : '${g.clocks[g.active]}s',
                  style: const TextStyle(fontSize: 28)),
            ],
          ),
        Text('Level ${g.level}',
            style: TextStyle(
                fontSize: g.isLocalBattle && g.playerCount > 4 ? 16 : 20,
                fontWeight: FontWeight.w800)),
        if (!(g.isLocalBattle && g.playerCount > 4)) Text('Streak ${g.streak}'),
        SizedBox(height: g.isLocalBattle && g.playerCount > 4 ? 4 : 8),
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
                      onPressed: awaitingHandoff
                          ? null
                          : () {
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
              if (awaitingHandoff) return;
              final ok = g.submit(v);
              answer.clear();
              _afterMove(ok);
            },
          ),
        if (g.difficulty == Difficulty.hard && g.mode != Mode.hangman)
          FilledButton(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: awaitingHandoff
                ? null
                : () {
                    final ok = g.submit(answer.text);
                    answer.clear();
                    _afterMove(ok);
                  },
            child: const Text('Submit'),
          ),
        LetterKeys(
          guessed: (c) => g.guessed.contains(c),
          onLetter: (c) {
            if (awaitingHandoff) return;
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
                onPressed:
                    awaitingHandoff || g.hints == 0 || g.mode == Mode.duel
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
                onPressed: awaitingHandoff
                    ? null
                    : () {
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
