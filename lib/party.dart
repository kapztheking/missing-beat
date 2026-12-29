import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'config.dart';
import 'engine.dart';
import 'music.dart';
import 'party_client.dart';
import 'party_protocol.dart';
import 'party_scan.dart';
import 'profile_store.dart';

class PartyRoomPage extends StatefulWidget {
  const PartyRoomPage({
    super.key,
    this.client,
    this.scanQr,
  });

  final PartyClient? client;
  final Future<String?> Function(BuildContext context)? scanQr;

  @override
  State<PartyRoomPage> createState() => _PartyRoomPageState();
}

class _PartyRoomPageState extends State<PartyRoomPage> with WidgetsBindingObserver {
  late final PartyClient client;
  late final bool _ownsClient;
  final name = TextEditingController();
  final code = TextEditingController();
  final answer = TextEditingController();
  StreamSubscription? _sub;
  PartySnapshot? room;
  String error = '';
  String difficulty = 'easy';
  String category = allSongsCategory;
  String? expandedGenre;
  bool hosting = false;
  bool joining = false;
  bool busy = false;
  Timer? clock;
  int remainingMs = 0;
  String? lastQuestionKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsClient = widget.client == null;
    client = widget.client ?? PartyClient();
    final profile = ProfileStore.active;
    if (profile.hasName) name.text = profile.displayName;
    _sub = client.messages.listen(_onMessage);
    if (widget.client != null || gameApiEnabled) {
      unawaited(client.warmUp());
    }
    clock = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || room == null) return;
      if (room!.isCountdown) {
        final left =
            room!.countdownDeadline - DateTime.now().millisecondsSinceEpoch;
        setState(() => remainingMs = left < 0 ? 0 : left);
        return;
      }
      if (room?.question == null) return;
      final left = room!.question!.deadline - DateTime.now().millisecondsSinceEpoch;
      setState(() => remainingMs = left < 0 ? 0 : left);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && client.code != null) {
      client.connect();
      GameMusic.instance.resume();
    } else if (state != AppLifecycleState.resumed) {
      GameMusic.instance.pause();
    }
  }

  void _onMessage(Map<String, dynamic> message) {
    if (!mounted) return;
    if (message['type'] == 'error') {
      final text = '${message['error'] ?? 'Something went wrong'}';
      if (room != null &&
          room!.phase != 'lobby' &&
          (text.contains('No question') || text.contains('Already answered'))) {
        return;
      }
      setState(() {
        error = text;
        busy = false;
      });
      return;
    }
    if (message['type'] == 'pong') return;
    if (message['code'] != null) {
      try {
        final snapshot = PartySnapshot.fromJson(message);
        setState(() {
          room = snapshot;
          error = '';
          busy = false;
          remainingMs = snapshot.isCountdown
              ? snapshot.countdownRemainingMs
              : snapshot.question?.remainingMs ?? 0;
          difficulty = snapshot.difficulty;
          category = snapshot.category;
        });
        _syncMusic(snapshot);
        if (snapshot.phase == 'reveal') {
          final correct = snapshot.you?['lastCorrect'] == true;
          if (GameMusic.instance.sfxOn) {
            HapticFeedback.mediumImpact();
            SystemSound.play(
                correct ? SystemSoundType.click : SystemSoundType.alert);
          }
        }
      } catch (_) {
        setState(() {
          error = 'Could not read the room update. Try again.';
          busy = false;
        });
      }
      return;
    }
  }

  void _syncMusic(PartySnapshot snapshot) {
    final question = snapshot.question;
    if (snapshot.phase == 'question' && question != null) {
      final key = '${question.index}|${question.clue}|${question.artist}';
      if (key != lastQuestionKey) {
        lastQuestionKey = key;
        GameMusic.instance.play();
      }
      return;
    }
    if ((snapshot.phase == 'reveal' || snapshot.phase == 'results') &&
        question?.answer != null) {
      GameMusic.instance.playQuestionParts(
        clue: question!.clue,
        answer: question.answer!,
        artist: question.artist,
      );
      return;
    }
    if (snapshot.phase == 'lobby' ||
        snapshot.phase == 'countdown' ||
        snapshot.phase == 'results') {
      GameMusic.instance.playMenu();
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
    } catch (err) {
      if (mounted) {
        setState(() {
          error = friendlyPartyError(err);
          busy = false;
        });
      }
    }
  }

  String get _playerName {
    final value = name.text.trim();
    return value.isEmpty ? 'Player' : value;
  }

  Future<void> _host() => _run(() async {
        hosting = true;
        joining = false;
        await client.create(
          name: _playerName,
          difficulty: difficulty,
          category: category,
        );
      });

  Future<void> _join() => _run(() async {
        joining = true;
        hosting = false;
        final roomCode = normalizePartyCode(code.text);
        if (!isPartyCode(roomCode)) {
          throw Exception('Enter the 4-letter room code');
        }
        await client.join(name: _playerName, code: roomCode);
      });

  Future<void> _scan() async {
    final scanned = widget.scanQr != null
        ? await widget.scanQr!(context)
        : await Navigator.of(context).push<String>(
            MaterialPageRoute(builder: (_) => const PartyScanPage()),
          );
    if (scanned == null || !mounted) return;
    setState(() => code.text = normalizePartyCode(scanned));
    await _join();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
    _sub?.cancel();
    name.dispose();
    code.dispose();
    answer.dispose();
    if (_ownsClient) {
      client.leave();
    }
    GameMusic.instance.playMenu();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!gameApiEnabled && widget.client == null) {
      return const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Party Room needs the online game server. Solo, local battle, hangman, and the daily challenge still work on this iPhone.',
            style: TextStyle(fontSize: 20),
          ),
        ),
      );
    }
    final snapshot = room;
    if (snapshot?.phase == 'countdown') {
      return Scaffold(
        body: _partyCountdownOverlay(snapshot!),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Party Room'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () async {
            await client.leave();
            if (context.mounted) Navigator.of(context).maybePop();
          },
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    if (snapshot == null)
                      ..._entry()
                    else if (snapshot.phase == 'lobby')
                      ..._lobby(snapshot)
                    else if (snapshot.phase == 'results')
                      ..._results(snapshot)
                    else
                      ..._play(snapshot),
                    if (busy) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(
                          key: ValueKey('party-connecting-bar')),
                      const SizedBox(height: 8),
                      const Text(
                        partyConnectingMessage,
                        key: ValueKey('party-connecting'),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(error,
                            key: const ValueKey('party-error'),
                            style: const TextStyle(color: Colors.orangeAccent)),
                      ),
                  ],
                ),
                if (snapshot?.phase == 'reveal')
                  Positioned.fill(child: _partyFeedbackOverlay(snapshot!)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _entry() {
    final compact = MediaQuery.sizeOf(context).height < 700;
    if (!hosting && !joining) {
      return [
        const Text('Party Room',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text(
            'Up to 20 phones. Same question at the same time. Fastest correct answers score more. 3 lives, last player standing.'),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('party-host'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              backgroundColor: const Color(0xffc026d3)),
          onPressed: () => setState(() => hosting = true),
          child: const Text('Host',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const ValueKey('party-join'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => setState(() => joining = true),
          child: const Text('Join',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ),
      ];
    }
    return [
      Text(hosting ? 'Host a room' : 'Join a room',
          style: TextStyle(
              fontSize: compact ? 26 : 30, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('party-name'),
        controller: name,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
            labelText: 'Your name', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 12),
      if (hosting) ..._hostSetup(compact) else ..._joinSetup(),
      TextButton(
        onPressed: busy
            ? null
            : () => setState(() {
                  hosting = false;
                  joining = false;
                }),
        child: const Text('Back'),
      ),
    ];
  }

  List<Widget> _hostSetup(bool compact) {
    return [
      const Text('Difficulty', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: difficulty == 'easy'
                ? FilledButton(
                    key: const ValueKey('party-easy'),
                    onPressed: () => setState(() => difficulty = 'easy'),
                    child: const Text('Easy'),
                  )
                : OutlinedButton(
                    key: const ValueKey('party-easy'),
                    onPressed: () => setState(() => difficulty = 'easy'),
                    child: const Text('Easy'),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: difficulty == 'hard'
                ? FilledButton(
                    key: const ValueKey('party-hard'),
                    onPressed: () => setState(() => difficulty = 'hard'),
                    child: const Text('Hard'),
                  )
                : OutlinedButton(
                    key: const ValueKey('party-hard'),
                    onPressed: () => setState(() => difficulty = 'hard'),
                    child: const Text('Hard'),
                  ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const ValueKey('party-category'),
        initialValue: catalogGenreOrder.contains(category) ||
                parseGenreDecade(category) != null
            ? (parseGenreDecade(category)?.genre ?? category)
            : category,
        decoration: const InputDecoration(
            labelText: 'Category', border: OutlineInputBorder()),
        items: [
          for (final value in [
            allSongsCategory,
            ...playableCategories().where((item) => item != allSongsCategory),
          ])
            DropdownMenuItem(
              value: value,
              child: Text(categoryLabel(value)),
            ),
        ],
        onChanged: (value) {
          if (value == null) return;
          setState(() {
            category = value;
            expandedGenre = catalogGenreOrder.contains(value) ? value : null;
          });
        },
      ),
      if (expandedGenre != null) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _decadeChip(
              key: ValueKey('party-genre-all-$expandedGenre'),
              label: 'All ${genreShortLabel(expandedGenre!)}',
              selected: category == expandedGenre,
              onSelected: () => setState(() => category = expandedGenre!),
            ),
            for (final decade in playableGenreDecades(expandedGenre!))
              _decadeChip(
                key: ValueKey('party-genre-decade-$expandedGenre-$decade'),
                label: decade,
                selected:
                    category == genreDecadeCategory(expandedGenre!, decade),
                onSelected: () => setState(() =>
                    category = genreDecadeCategory(expandedGenre!, decade)),
              ),
          ],
        ),
      ],
      SizedBox(height: compact ? 12 : 16),
      FilledButton(
        key: const ValueKey('party-create'),
        style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: const Color(0xffc026d3)),
        onPressed: busy ? null : _host,
        child: busy
            ? const _PartyBusyLabel(label: 'Creating room…')
            : const Text('Create room'),
      ),
    ];
  }

  Widget _decadeChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return FilterChip(
      key: key,
      label: Text(label),
      selected: selected,
      showCheckmark: true,
      selectedColor: const Color(0xffc026d3),
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : null,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
      ),
      onSelected: busy ? null : (_) => onSelected(),
    );
  }

  List<Widget> _joinSetup() {
    return [
      TextField(
        key: const ValueKey('party-code'),
        controller: code,
        textCapitalization: TextCapitalization.characters,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z]')),
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: const InputDecoration(
            labelText: 'Room code', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const ValueKey('party-join-submit'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: busy ? null : _join,
        child: busy
            ? const _PartyBusyLabel(label: 'Joining room…')
            : const Text('Join room'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const ValueKey('party-scan'),
        onPressed: busy ? null : _scan,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan QR code'),
      ),
    ];
  }

  List<Widget> _lobby(PartySnapshot snapshot) {
    final compact = MediaQuery.sizeOf(context).height < 700 ||
        MediaQuery.sizeOf(context).width < 360;
    return [
      Text(snapshot.isHost ? 'Your room is open' : 'Waiting for the host',
          style: TextStyle(
              fontSize: compact ? 22 : 26, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text(
        '${snapshot.difficulty == 'hard' ? 'Hard · type the word' : 'Easy · multiple choice'} · ${categoryLabel(snapshot.category)}',
        style: const TextStyle(color: Color(0xffe6baff)),
      ),
      const SizedBox(height: 6),
      const Text(
        partyPointsCompactSummary,
        key: ValueKey('party-points-summary'),
        textAlign: TextAlign.center,
        style: TextStyle(
            fontWeight: FontWeight.w700, color: Color(0xfffbbf24)),
      ),
      const Text(
        partyPointsCompactFloor,
        textAlign: TextAlign.center,
        style: TextStyle(
            fontWeight: FontWeight.w700, color: Color(0xfffbbf24)),
      ),
      SizedBox(height: compact ? 8 : 16),
      Center(
        child: Text(
          snapshot.code,
          key: const ValueKey('party-room-code'),
          style: TextStyle(
              fontSize: compact ? 36 : 52,
              fontWeight: FontWeight.w900,
              letterSpacing: 8),
        ),
      ),
      if (snapshot.isHost) ...[
        const SizedBox(height: 8),
        Center(
          child: Container(
            key: const ValueKey('party-qr'),
            padding: const EdgeInsets.all(8),
            color: Colors.white,
            child: QrImageView(
              data: snapshot.qr,
              size: compact ? 132 : 188,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text('Friends can scan this QR or type the code.',
            textAlign: TextAlign.center),
      ],
      const SizedBox(height: 16),
      Text('${snapshot.players.length} / ${snapshot.maxPlayers} players',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      for (final player in snapshot.players)
        ListTile(
          key: ValueKey('party-lobby-${player.id}'),
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Icon(player.connected ? Icons.phone_iphone : Icons.phone_disabled),
          title: Text(player.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Text(player.host ? 'Host' : (player.connected ? 'Ready' : 'Away')),
        ),
      const SizedBox(height: 8),
      _partyPointsBreakdown(snapshot, compact: compact),
      const SizedBox(height: 16),
      if (snapshot.isHost)
        FilledButton(
          key: const ValueKey('party-start'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: const Color(0xffc026d3)),
          onPressed: snapshot.players.length >= partyMinPlayers
              ? () => client.start()
              : null,
          child: const Text('Start'),
        )
      else
        const Text('The host will start when everyone is in.',
            textAlign: TextAlign.center),
    ];
  }

  Widget _partyPointsBreakdown(PartySnapshot snapshot, {required bool compact}) {
    final points =
        snapshot.speedPoints.isEmpty ? partySpeedPoints : snapshot.speedPoints;
    return Container(
      key: const ValueKey('party-points-breakdown'),
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(12, compact ? 10 : 12, 12, compact ? 10 : 12),
      decoration: BoxDecoration(
        color: const Color(0xcc1a1233),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xff4c1d95)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Points',
            key: ValueKey('party-points-title'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            partyRuleFastestFinger,
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xffe6baff)),
          ),
          const SizedBox(height: 10),
          for (var row = 0; row < (points.length / 2).ceil(); row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(child: _partyPointsCell(row, points, compact)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: row + (points.length / 2).ceil() < points.length
                        ? _partyPointsCell(
                            row + (points.length / 2).ceil(), points, compact)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            partyPointsZeroNote,
            key: ValueKey('party-points-zero'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Color(0xffe6baff)),
          ),
        ],
      ),
    );
  }

  Widget _partyPointsCell(int index, List<int> points, bool compact) {
    final rank = index + 1;
    return Text(
      '${partyPlaceLabel(rank)}  ${points[index]}',
      key: ValueKey('party-points-rank-$rank'),
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: compact ? 13 : 14,
        fontWeight: rank <= 3 ? FontWeight.w800 : FontWeight.w600,
        color: rank == 1 ? const Color(0xfffbbf24) : null,
      ),
    );
  }

  Widget _partyCountdownOverlay(PartySnapshot snapshot) {
    final compact = MediaQuery.sizeOf(context).height < 700 ||
        MediaQuery.sizeOf(context).width < 360;
    final digit = partyCountdownDigit(remainingMs);
    final rules = partyCountdownRules(snapshot.difficulty);
    return ColoredBox(
      key: const ValueKey('party-countdown'),
      color: const Color(0xff100b25),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                  horizontal: 20, vertical: compact ? 12 : 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    partyCountdownHeadline,
                    key: const ValueKey('party-countdown-headline'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: compact ? 18 : 22,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xffe6baff),
                      letterSpacing: 1.2,
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 16),
                  Text(
                    '$digit',
                    key: const ValueKey('party-countdown-digit'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: compact ? 88 : 112,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xfff0abfc),
                    ),
                  ),
                  SizedBox(height: compact ? 12 : 20),
                  for (final rule in rules)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        rule,
                        key: ValueKey('party-countdown-rule-$rule'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: compact ? 15 : 17,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                  SizedBox(height: compact ? 10 : 16),
                  Container(
                    key: const ValueKey('party-countdown-points'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xcc1a1233),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Text(
                          partyPointsCompactSummary,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: compact ? 13 : 14,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xfffbbf24),
                          ),
                        ),
                        Text(
                          partyPointsCompactFloor,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: compact ? 13 : 14,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xfffbbf24),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          partyPointsZeroNote,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: compact ? 12 : 13,
                            color: const Color(0xffe6baff),
                          ),
                        ),
                      ],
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

  List<Widget> _scoreboard(PartySnapshot snapshot) {
    final compact = MediaQuery.sizeOf(context).width < 360 || snapshot.players.length > 4;
    final crowded = snapshot.players.length > 8;
    return [
      for (var row = 0; row < (snapshot.players.length / 2).ceil(); row++)
        Padding(
          padding: EdgeInsets.only(bottom: crowded ? 4 : 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var col = 0; col < 2; col++) ...[
                if (col == 1) SizedBox(width: crowded ? 4 : 6),
                Expanded(
                  child: row * 2 + col < snapshot.players.length
                      ? _chip(snapshot.players[row * 2 + col], compact, crowded)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
    ];
  }

  Widget _chip(PartyPlayer player, bool compact, bool crowded) {
    final leading = player.leading;
    return Opacity(
      opacity: player.eliminated ? 0.55 : 1,
      child: Container(
        key: ValueKey('party-player-${player.id}'),
        padding: EdgeInsets.symmetric(
            horizontal: crowded ? 6 : 8, vertical: crowded ? 4 : (compact ? 6 : 8)),
        decoration: BoxDecoration(
          color: player.answered && !player.eliminated
              ? const Color(0xff7c3aed)
              : const Color(0xcc1a1233),
          borderRadius: BorderRadius.circular(12),
          border: leading
              ? Border.all(color: const Color(0xfffbbf24), width: 2)
              : null,
        ),
        child: Column(
          children: [
            Text(player.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: crowded ? 13 : 14,
                    fontWeight: FontWeight.w800,
                    decoration:
                        player.eliminated ? TextDecoration.lineThrough : null)),
            Text(player.eliminated ? 'OUT' : battleLivesLabel(player.lives),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: crowded ? 12 : 14, fontWeight: FontWeight.w800)),
            Text('${player.score} pts',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: crowded ? 11 : 12)),
            if (leading)
              Text('LEAD',
                  key: ValueKey('party-lead-${player.id}'),
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Color(0xfffbbf24))),
            if (player.lastRank != null)
              Text(partyPlaceLabel(player.lastRank!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  List<Widget> _play(PartySnapshot snapshot) {
    final question = snapshot.question;
    final seconds = (remainingMs / 1000).ceil();
    final locked = snapshot.youAnswered || snapshot.youEliminated || snapshot.phase != 'question';
    return [
      if (snapshot.leaderLabel.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            snapshot.leaderLabel,
            key: const ValueKey('party-leader'),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Color(0xfffbbf24)),
          ),
        ),
      ..._scoreboard(snapshot),
      const SizedBox(height: 8),
      Text('$seconds s',
          key: const ValueKey('party-timer'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
      if (snapshot.youEliminated)
        const Text('You are OUT — hang tight for the results.',
            textAlign: TextAlign.center),
      if (snapshot.phase == 'question' && snapshot.youAnswered)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            _lockedInLabel(snapshot),
            key: const ValueKey('party-locked-in'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      if (question != null)
        Card(
          key: const ValueKey('party-question'),
          color: const Color(0xcc1a1233),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(category == allSongsCategory
                    ? question.category
                    : categoryLabel(snapshot.category)),
                const SizedBox(height: 8),
                Text(question.clue,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.bold)),
                Text(question.mask,
                    style: const TextStyle(
                        fontSize: 22, color: Colors.purpleAccent)),
                Text(question.artist),
                if (question.answer != null) ...[
                  const SizedBox(height: 8),
                  Text('Answer: ${question.answer}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
        ),
      if (snapshot.phase == 'question' && question != null && !snapshot.youEliminated) ...[
        const SizedBox(height: 8),
        if (snapshot.difficulty == 'easy' && question.choices != null)
          Wrap(
            key: const ValueKey('party-choices'),
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final choice in question.choices!)
                FilledButton(
                  key: ValueKey('party-choice-$choice'),
                  onPressed: locked
                      ? null
                      : () {
                          client.answer(choice);
                        },
                  child: Text(choice),
                ),
            ],
          )
        else ...[
          TextField(
            key: const ValueKey('party-answer'),
            controller: answer,
            enabled: !locked,
            decoration: const InputDecoration(
                labelText: 'Missing word', border: OutlineInputBorder()),
            onSubmitted: locked
                ? null
                : (value) {
                    client.answer(value);
                    answer.clear();
                  },
          ),
          FilledButton(
            onPressed: locked
                ? null
                : () {
                    client.answer(answer.text);
                    answer.clear();
                  },
            child: const Text('Submit'),
          ),
        ],
      ],
    ];
  }

  String _lockedInLabel(PartySnapshot snapshot) {
    if (snapshot.youLastCorrect == true) {
      return '${partyCorrectHeadline(correct: true, rank: snapshot.youLastRank, points: snapshot.youLastPoints)}. Waiting for the others…';
    }
    if (snapshot.youLastCorrect == false) {
      return 'Wrong · 0 pts. Waiting for the others…';
    }
    return 'Answer locked in. Waiting for the others…';
  }

  Widget _partyFeedbackOverlay(PartySnapshot snapshot) {
    final correct = snapshot.you?['lastCorrect'] == true;
    final eliminated = snapshot.youEliminated;
    final name = '${snapshot.you?['name'] ?? 'You'}';
    final answer = snapshot.question?.answer ?? snapshot.reveal?['answer'];
    final title = snapshot.question?.title ?? snapshot.reveal?['title'];
    final artist = snapshot.question?.artist ?? snapshot.reveal?['artist'];
    final headline = partyCorrectHeadline(
      correct: correct,
      rank: snapshot.youLastRank,
      points: snapshot.youLastPoints,
      eliminated: eliminated,
    );
    final placements = snapshot.roundPlacements;
    return ColoredBox(
      key: const ValueKey('party-feedback'),
      color: const Color(0xee100b25),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  correct ? Icons.check_circle : Icons.cancel,
                  key: ValueKey(
                      correct ? 'party-feedback-correct' : 'party-feedback-wrong'),
                  size: 72,
                  color: correct ? const Color(0xff4ade80) : const Color(0xfffb7185),
                ),
                const SizedBox(height: 12),
                Text(
                  headline,
                  key: const ValueKey('party-feedback-headline'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: correct ? const Color(0xff4ade80) : const Color(0xfffb7185),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  name,
                  key: const ValueKey('party-feedback-player'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  title != null ? '$title — $artist' : 'Answer: $answer',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, color: Color(0xffe6baff)),
                ),
                if (snapshot.leaderLabel.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    snapshot.leaderLabel,
                    key: const ValueKey('party-feedback-leader'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xfffbbf24)),
                  ),
                ],
                if (placements.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('This round',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final row in placements)
                    Padding(
                      key: ValueKey('party-round-${row.id}'),
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        row.correct
                            ? '${partyPlaceLabel(row.rank ?? 0)}  ${row.name}  +${row.points} pts'
                            : '${row.name}  ${row.timedOut ? 'Time up' : 'Wrong'}  +0 pts',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _results(PartySnapshot snapshot) {
    return [
      Text(snapshot.result ?? 'Results',
          key: const ValueKey('party-result'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      for (final row in snapshot.standings ?? const <PartyStanding>[])
        Container(
          key: ValueKey('party-podium-${row.id}'),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: row.place == 1 ? const Color(0xffc026d3) : const Color(0xcc1a1233),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              SizedBox(
                  width: 40,
                  child: Text('${row.place}',
                      style: const TextStyle(fontWeight: FontWeight.w800))),
              Expanded(
                  child: Text(row.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  row.eliminated
                      ? 'OUT · ${row.score} pts'
                      : '${battleLivesLabel(row.lives)} · ${row.score} pts',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
      if (snapshot.isHost)
        FilledButton(
          key: const ValueKey('party-play-again'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: const Color(0xffc026d3)),
          onPressed: () => client.playAgain(),
          child: const Text('Play Again'),
        )
      else
        const Text('Waiting for the host to start another game.',
            textAlign: TextAlign.center),
    ];
  }
}

class _PartyBusyLabel extends StatelessWidget {
  const _PartyBusyLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 10),
        Text(label),
      ],
    );
  }
}
