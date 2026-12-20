import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'local_store.dart';

const profileNamePattern = r'^[\p{L}\p{N} _-]{1,24}$';

bool isValidProfileName(String name) =>
    RegExp(profileNamePattern, unicode: true).hasMatch(name.trim());

class PlayerProfile {
  PlayerProfile({
    required this.id,
    this.name = '',
    this.xp = 0,
    this.played = 0,
    this.bestScore = 0,
    this.bestLevel = 1,
    this.bestRush = 0,
    this.bestSolo = 0,
    this.bestHangman = 0,
    this.bestStreak = 0,
    this.correct = 0,
    this.attempts = 0,
    List<Map<String, dynamic>>? history,
  }) : history = history ?? [];

  final String id;
  String name;
  int xp;
  int played;
  int bestScore;
  int bestLevel;
  int bestRush;
  int bestSolo;
  int bestHangman;
  int bestStreak;
  int correct;
  int attempts;
  List<Map<String, dynamic>> history;

  String get displayName => name.trim().isEmpty ? 'Guest' : name.trim();
  bool get hasName => name.trim().isNotEmpty;

  int bestForMode(String mode) => switch (mode) {
        'Rush' => bestRush,
        'Solo' => bestSolo,
        'Hangman' => bestHangman,
        _ => bestScore,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'xp': xp,
        'played': played,
        'bestScore': bestScore,
        'bestLevel': bestLevel,
        'bestRush': bestRush,
        'bestSolo': bestSolo,
        'bestHangman': bestHangman,
        'bestStreak': bestStreak,
        'correct': correct,
        'attempts': attempts,
        'history': history,
      };

  factory PlayerProfile.fromJson(Map<String, dynamic> json) {
    int asInt(Object? value, [int fallback = 0]) =>
        value is int ? value : int.tryParse('$value') ?? fallback;
    final rawHistory = json['history'];
    return PlayerProfile(
      id: '${json['id'] ?? ''}',
      name: json['name'] is String ? json['name'] as String : '',
      xp: asInt(json['xp']),
      played: asInt(json['played']),
      bestScore: asInt(json['bestScore']),
      bestLevel: asInt(json['bestLevel'], 1).clamp(1, 999),
      bestRush: asInt(json['bestRush']),
      bestSolo: asInt(json['bestSolo']),
      bestHangman: asInt(json['bestHangman']),
      bestStreak: asInt(json['bestStreak']),
      correct: asInt(json['correct']),
      attempts: asInt(json['attempts']),
      history: rawHistory is List
          ? rawHistory
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList()
          : [],
    );
  }
}

class ScoreRecord {
  const ScoreRecord({
    required this.profile,
    required this.newPersonalBest,
    required this.modeBest,
    required this.overallBest,
    required this.bestLevel,
  });

  final PlayerProfile profile;
  final bool newPersonalBest;
  final int modeBest;
  final int overallBest;
  final int bestLevel;
}

class ProfileStore {
  static const prefsKey = 'mb-player-profiles';
  static SharedPreferences? _prefs;
  static List<PlayerProfile> _profiles = [];
  static String _activeId = '';
  static bool _loaded = false;

  static List<PlayerProfile> get profiles => List.unmodifiable(_profiles);
  static PlayerProfile get active {
    if (_profiles.isEmpty) {
      _profiles = [_guest()];
      _activeId = _profiles.first.id;
    }
    return _profiles.firstWhere((profile) => profile.id == _activeId,
        orElse: () => _profiles.first);
  }

  static PlayerProfile _guest() =>
      PlayerProfile(id: 'guest', name: '', bestLevel: 1);

  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(prefsKey);
    if (raw != null && raw.isNotEmpty) {
      _read(raw);
    } else {
      await _migrateLegacy();
    }
    if (_profiles.isEmpty) {
      _profiles = [_guest()];
      _activeId = _profiles.first.id;
      await _persist();
    }
    _loaded = true;
  }

  static void _read(String raw) {
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final list = data['profiles'];
      _profiles = list is List
          ? list
              .whereType<Map>()
              .map((row) => PlayerProfile.fromJson(Map<String, dynamic>.from(row)))
              .where((profile) => profile.id.isNotEmpty)
              .toList()
          : [];
      _activeId = '${data['activeId'] ?? ''}';
      if (_profiles.isNotEmpty &&
          _profiles.every((profile) => profile.id != _activeId)) {
        _activeId = _profiles.first.id;
      }
    } catch (_) {
      _profiles = [];
      _activeId = '';
    }
  }

  static Future<void> _migrateLegacy() async {
    final legacy = await LocalStore.read(
        LocalStore.profileKey, {'name': '', 'xp': 0, 'history': []});
    final name = legacy['name'] is String ? legacy['name'] as String : '';
    final history = legacy['history'] is List
        ? (legacy['history'] as List)
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList()
        : <Map<String, dynamic>>[];
    final profile = PlayerProfile(
      id: name.trim().isEmpty ? 'guest' : 'legacy',
      name: name,
      xp: legacy['xp'] is int ? legacy['xp'] as int : 0,
      played: legacy['played'] is int ? legacy['played'] as int : 0,
      bestScore: legacy['bestScore'] is int ? legacy['bestScore'] as int : 0,
      bestStreak: legacy['bestStreak'] is int ? legacy['bestStreak'] as int : 0,
      correct: legacy['correct'] is int ? legacy['correct'] as int : 0,
      attempts: legacy['attempts'] is int ? legacy['attempts'] as int : 0,
      history: history,
    );
    _profiles = [profile];
    _activeId = profile.id;
    await _persist();
  }

  static Future<void> _persist() async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(
      prefsKey,
      jsonEncode({
        'activeId': _activeId,
        'profiles': _profiles.map((profile) => profile.toJson()).toList(),
      }),
    );
  }

  static Future<PlayerProfile> create(String name) async {
    await ensureLoaded();
    final trimmed = name.trim();
    if (!isValidProfileName(trimmed)) {
      throw ArgumentError('Use 1–24 letters, numbers, or spaces.');
    }
    final profile = PlayerProfile(
      id: 'p${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
    );
    _profiles.removeWhere(
        (existing) => existing.id == 'guest' && !existing.hasName && existing.played == 0);
    _profiles.add(profile);
    _activeId = profile.id;
    await _persist();
    return profile;
  }

  static Future<void> switchTo(String id) async {
    await ensureLoaded();
    if (_profiles.any((profile) => profile.id == id)) {
      _activeId = id;
      await _persist();
    }
  }

  static Future<void> renameActive(String name) async {
    await ensureLoaded();
    final trimmed = name.trim();
    if (!isValidProfileName(trimmed)) {
      throw ArgumentError('Use 1–24 letters, numbers, or spaces.');
    }
    active.name = trimmed;
    await _persist();
  }

  static Future<ScoreRecord> record(
    String mode,
    String detail,
    int score, {
    int streak = 0,
    int correct = 0,
    int attempts = 0,
    int level = 1,
  }) async {
    await ensureLoaded();
    final profile = active;
    final previousModeBest = profile.bestForMode(mode);
    final previousOverall = profile.bestScore;
    final previousLevel = profile.bestLevel;
    profile.xp += score;
    profile.played += 1;
    profile.correct += correct;
    profile.attempts += attempts;
    if (score > profile.bestScore) profile.bestScore = score;
    if (streak > profile.bestStreak) profile.bestStreak = streak;
    if (level > profile.bestLevel) profile.bestLevel = level;
    switch (mode) {
      case 'Rush':
        if (score > profile.bestRush) profile.bestRush = score;
      case 'Solo':
        if (score > profile.bestSolo) profile.bestSolo = score;
      case 'Hangman':
        if (score > profile.bestHangman) profile.bestHangman = score;
    }
    profile.history.insert(0, {'mode': mode, 'detail': detail});
    if (profile.history.length > 20) {
      profile.history = profile.history.take(20).toList();
    }
    await _persist();
    final modeBest = profile.bestForMode(mode);
    final newPersonalBest = score > 0 &&
        (score > previousModeBest ||
            score > previousOverall ||
            level > previousLevel);
    return ScoreRecord(
      profile: profile,
      newPersonalBest: newPersonalBest,
      modeBest: modeBest,
      overallBest: profile.bestScore,
      bestLevel: profile.bestLevel,
    );
  }

  static Future<void> resetForTests() async {
    _loaded = false;
    _profiles = [];
    _activeId = '';
    _prefs = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefsKey);
  }
}
