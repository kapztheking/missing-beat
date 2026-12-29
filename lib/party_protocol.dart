const partyQrPrefix = 'MBPARTY:';
const partyMaxPlayers = 20;
const partyMinPlayers = 2;
const partyProtocol = 2;
const partyCountdownMs = 3000;
const partySpeedPoints = [
  100, 95, 90, 85, 80, 75, 70, 65, 60, 55, 50, 45, 40, 35, 30, 25, 20, 15, 11, 10,
];

const partyCountdownHeadline = 'Get ready';
const partyRuleGuessWord = 'Guess the missing word in the song title.';
const partyRuleArtistUnderneath = 'The artist is shown underneath.';
const partyRuleTapWord = 'Tap the right word.';
const partyRuleTypeWord = 'Type the missing word.';
const partyRuleFastestFinger = 'Fastest finger gets the most points.';
const partyPointsZeroNote = 'Wrong answers and timeouts earn 0 points and cost a life.';
const partyPointsCompactSummary = '1st 100 · 2nd 95 · 3rd 90';
const partyPointsCompactFloor = '… · 19th 11 · 20th 10';

List<String> partyCountdownRules(String difficulty) => [
      partyRuleGuessWord,
      partyRuleArtistUnderneath,
      difficulty == 'hard' ? partyRuleTypeWord : partyRuleTapWord,
      partyRuleFastestFinger,
    ];

int partyCountdownDigit(int remainingMs) {
  if (remainingMs <= 0) return 1;
  final seconds = (remainingMs / 1000).ceil();
  if (seconds > 3) return 3;
  if (seconds < 1) return 1;
  return seconds;
}

int partySpeedPointsForRank(int rank) {
  if (rank < 1) return 0;
  if (rank <= partySpeedPoints.length) return partySpeedPoints[rank - 1];
  return partySpeedPoints.last;
}

String partyPlaceLabel(int rank) {
  if (rank < 1) return '';
  final teen = rank % 100;
  if (teen >= 11 && teen <= 13) return '${rank}th';
  switch (rank % 10) {
    case 1:
      return '${rank}st';
    case 2:
      return '${rank}nd';
    case 3:
      return '${rank}rd';
    default:
      return '${rank}th';
  }
}

String partyCorrectHeadline({
  required bool correct,
  int? rank,
  int points = 0,
  bool eliminated = false,
}) {
  if (correct && rank != null && rank > 0) {
    final earned = points > 0 ? points : partySpeedPointsForRank(rank);
    return 'Correct! ${partyPlaceLabel(rank)} (+$earned pts)';
  }
  if (correct) return 'Correct!';
  if (eliminated) return 'OUT';
  return 'Wrong';
}

String normalizePartyCode(String value) {
  var raw = value.trim().toUpperCase();
  if (raw.startsWith(partyQrPrefix)) {
    raw = raw.substring(partyQrPrefix.length);
  }
  return raw.replaceAll(RegExp(r'[^A-Z]'), '');
}

bool isPartyCode(String value) =>
    RegExp(r'^[ABCDEFGHJKMNPQRSTUVWXYZ]{4}$').hasMatch(normalizePartyCode(value));

String partyQrPayload(String code) => '$partyQrPrefix${normalizePartyCode(code)}';

String partySocketUrl(String api) {
  final uri = Uri.parse(api);
  final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
  return Uri(
    scheme: scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: '/party',
  ).toString();
}

String partyHealthUrl(String api) {
  final uri = Uri.parse(api.trim());
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: '/health',
  ).toString();
}

const partyConnectingMessage =
    'Connecting to server… waking up can take up to a minute';

const partyUnreachableMessage =
    'Could not reach the Party Room server. Check your connection and try again.';

String friendlyPartyError(Object error) {
  var text = error.toString().trim();
  if (text.startsWith('Exception: ')) {
    text = text.substring('Exception: '.length);
  }
  if (text.startsWith('TimeoutException') ||
      text.contains('SocketException') ||
      text.contains('WebSocketChannelException') ||
      text.contains('Connection closed') ||
      text.contains('Connection failed')) {
    return partyUnreachableMessage;
  }
  return text.isEmpty ? partyUnreachableMessage : text;
}

bool isRetryablePartyError(Object error) {
  final text = error.toString().toLowerCase();
  const fatal = [
    'room not found',
    'already started',
    'taken',
    'full',
    'enter a name',
    'enter the 4-letter',
    'capacity reached',
    'invalid',
  ];
  return !fatal.any(text.contains);
}

class PartyPlayer {
  final String id;
  final String name;
  final bool host;
  final int lives;
  final int score;
  final bool connected;
  final bool answered;
  final bool eliminated;
  final bool left;
  final int? lastRank;
  final int lastPoints;
  final bool leading;

  const PartyPlayer({
    required this.id,
    required this.name,
    required this.host,
    required this.lives,
    required this.score,
    required this.connected,
    required this.answered,
    required this.eliminated,
    required this.left,
    this.lastRank,
    this.lastPoints = 0,
    this.leading = false,
  });

  factory PartyPlayer.fromJson(Map<String, dynamic> json) => PartyPlayer(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        host: json['host'] == true,
        lives: (json['lives'] as num?)?.toInt() ?? 0,
        score: (json['score'] as num?)?.toInt() ?? 0,
        connected: json['connected'] != false,
        answered: json['answered'] == true,
        eliminated: json['eliminated'] == true,
        left: json['left'] == true,
        lastRank: (json['lastRank'] as num?)?.toInt(),
        lastPoints: (json['lastPoints'] as num?)?.toInt() ?? 0,
        leading: json['leading'] == true,
      );
}

class PartyRoundResult {
  final String id;
  final String name;
  final bool correct;
  final bool timedOut;
  final int? rank;
  final int points;
  final int score;
  final int lives;
  final bool eliminated;

  const PartyRoundResult({
    required this.id,
    required this.name,
    required this.correct,
    required this.timedOut,
    required this.rank,
    required this.points,
    required this.score,
    required this.lives,
    required this.eliminated,
  });

  factory PartyRoundResult.fromJson(Map<String, dynamic> json) => PartyRoundResult(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        correct: json['correct'] == true,
        timedOut: json['timedOut'] == true,
        rank: (json['rank'] as num?)?.toInt(),
        points: (json['points'] as num?)?.toInt() ?? 0,
        score: (json['score'] as num?)?.toInt() ?? 0,
        lives: (json['lives'] as num?)?.toInt() ?? 0,
        eliminated: json['eliminated'] == true,
      );
}

class PartyQuestion {
  final int index;
  final String clue;
  final String artist;
  final String category;
  final String mask;
  final List<String>? choices;
  final int deadline;
  final int remainingMs;
  final String? answer;
  final String? title;

  const PartyQuestion({
    required this.index,
    required this.clue,
    required this.artist,
    required this.category,
    required this.mask,
    required this.choices,
    required this.deadline,
    required this.remainingMs,
    this.answer,
    this.title,
  });

  factory PartyQuestion.fromJson(Map<String, dynamic> json) => PartyQuestion(
        index: (json['index'] as num?)?.toInt() ?? 0,
        clue: '${json['clue'] ?? ''}',
        artist: '${json['artist'] ?? ''}',
        category: '${json['category'] ?? ''}',
        mask: '${json['mask'] ?? ''}',
        choices: (json['choices'] as List?)?.map((value) => '$value').toList(),
        deadline: (json['deadline'] as num?)?.toInt() ?? 0,
        remainingMs: (json['remainingMs'] as num?)?.toInt() ?? 0,
        answer: json['answer'] as String?,
        title: json['title'] as String?,
      );
}

class PartyStanding {
  final String id;
  final String name;
  final int score;
  final int lives;
  final int place;
  final bool eliminated;

  const PartyStanding({
    required this.id,
    required this.name,
    required this.score,
    required this.lives,
    required this.place,
    required this.eliminated,
  });

  factory PartyStanding.fromJson(Map<String, dynamic> json) => PartyStanding(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        score: (json['score'] as num?)?.toInt() ?? 0,
        lives: (json['lives'] as num?)?.toInt() ?? 0,
        place: (json['place'] as num?)?.toInt() ?? 0,
        eliminated: json['eliminated'] == true,
      );
}

class PartySnapshot {
  final String code;
  final String qr;
  final String phase;
  final String hostId;
  final String difficulty;
  final String category;
  final Map<String, dynamic>? you;
  final List<PartyPlayer> players;
  final PartyQuestion? question;
  final Map<String, dynamic>? reveal;
  final String? result;
  final List<PartyStanding>? standings;
  final String? winner;
  final String? token;
  final int protocol;
  final String scoring;
  final List<String> leaderIds;
  final int maxPlayers;
  final int minPlayers;
  final int countdownDeadline;
  final int countdownRemainingMs;
  final List<int> speedPoints;

  const PartySnapshot({
    required this.code,
    required this.qr,
    required this.phase,
    required this.hostId,
    required this.difficulty,
    required this.category,
    required this.you,
    required this.players,
    required this.question,
    required this.reveal,
    required this.result,
    required this.standings,
    required this.winner,
    this.token,
    this.protocol = 1,
    this.scoring = 'flat',
    this.leaderIds = const [],
    this.maxPlayers = partyMaxPlayers,
    this.minPlayers = partyMinPlayers,
    this.countdownDeadline = 0,
    this.countdownRemainingMs = 0,
    this.speedPoints = partySpeedPoints,
  });

  bool get isCountdown => phase == 'countdown';

  bool get isHost => you?['host'] == true;
  String get youId => '${you?['id'] ?? ''}';
  bool get youEliminated => you?['eliminated'] == true;
  bool get youAnswered => you?['answered'] == true;
  int? get youLastRank => (you?['lastRank'] as num?)?.toInt();
  int get youLastPoints => (you?['lastPoints'] as num?)?.toInt() ?? 0;
  bool? get youLastCorrect {
    final value = you?['lastCorrect'];
    if (value == true) return true;
    if (value == false) return false;
    return null;
  }

  List<PartyRoundResult> get roundPlacements {
    final raw = reveal?['placements'] ?? reveal?['results'];
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map) PartyRoundResult.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  String get leaderLabel {
    final leaders = players.where((player) => player.leading || leaderIds.contains(player.id)).toList();
    if (leaders.isEmpty) return '';
    if (leaders.length == 1) return '${leaders.first.name} leads · ${leaders.first.score} pts';
    return 'Tied for the lead · ${leaders.first.score} pts';
  }

  factory PartySnapshot.fromJson(Map<String, dynamic> json) => PartySnapshot(
        code: '${json['code'] ?? ''}',
        qr: '${json['qr'] ?? partyQrPayload('${json['code'] ?? ''}')}',
        phase: '${json['phase'] ?? 'lobby'}',
        hostId: '${json['hostId'] ?? ''}',
        difficulty: '${json['difficulty'] ?? 'easy'}',
        category: '${json['category'] ?? 'All'}',
        you: json['you'] is Map<String, dynamic>
            ? json['you'] as Map<String, dynamic>
            : json['you'] is Map
                ? Map<String, dynamic>.from(json['you'] as Map)
                : null,
        players: [
          for (final player in (json['players'] as List? ?? const []))
            PartyPlayer.fromJson(Map<String, dynamic>.from(player as Map)),
        ],
        question: json['question'] is Map
            ? PartyQuestion.fromJson(Map<String, dynamic>.from(json['question'] as Map))
            : null,
        reveal: json['reveal'] is Map
            ? Map<String, dynamic>.from(json['reveal'] as Map)
            : null,
        result: json['result'] as String?,
        standings: json['standings'] is List
            ? [
                for (final row in json['standings'] as List)
                  PartyStanding.fromJson(Map<String, dynamic>.from(row as Map)),
              ]
            : null,
        winner: json['winner'] as String?,
        token: json['token'] as String?,
        protocol: (json['protocol'] as num?)?.toInt() ?? 1,
        scoring: '${json['scoring'] ?? 'flat'}',
        leaderIds: [
          for (final id in (json['leaderIds'] as List? ?? const [])) '$id',
        ],
        maxPlayers: (json['maxPlayers'] as num?)?.toInt() ?? partyMaxPlayers,
        minPlayers: (json['minPlayers'] as num?)?.toInt() ?? partyMinPlayers,
        countdownDeadline: (json['countdownDeadline'] as num?)?.toInt() ?? 0,
        countdownRemainingMs:
            (json['countdownRemainingMs'] as num?)?.toInt() ?? 0,
        speedPoints: [
          for (final value in (json['speedPoints'] as List? ?? partySpeedPoints))
            (value as num).toInt(),
        ],
      );
}
