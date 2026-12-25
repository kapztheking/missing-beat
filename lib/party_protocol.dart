const partyQrPrefix = 'MBPARTY:';
const partyMaxPlayers = 8;
const partyMinPlayers = 2;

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
  });

  bool get isHost => you?['host'] == true;
  String get youId => '${you?['id'] ?? ''}';
  bool get youEliminated => you?['eliminated'] == true;
  bool get youAnswered => you?['answered'] == true;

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
      );
}
