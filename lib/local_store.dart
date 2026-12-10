import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class LocalStore {
  static const _storage = FlutterSecureStorage();
  static const profileKey = 'mb-local-profile';
  static const dailyKey = 'mb-local-daily';

  static Future<Map<String, dynamic>> read(String key, Map<String, dynamic> fallback) async {
    try {
      final raw = await _storage.read(key: key);
      if (raw == null || raw.isEmpty) return Map<String, dynamic>.from(fallback);
      final data = jsonDecode(raw);
      if (data is Map<String, dynamic>) return data;
    } catch (_) {}
    return Map<String, dynamic>.from(fallback);
  }

  static Future<void> write(String key, Map<String, dynamic> value) async {
    try { await _storage.write(key: key, value: jsonEncode(value)); } catch (_) {}
  }
}

class LocalProfile {
  static Future<Map<String, dynamic>> load() async {
    final data = await LocalStore.read(LocalStore.profileKey, {'name': '', 'xp': 0, 'history': []});
    data['name'] = data['name'] is String ? data['name'] : '';
    data['xp'] = data['xp'] is int ? data['xp'] : 0;
    data['history'] = data['history'] is List ? data['history'] : [];
    return data;
  }

  static Future<void> saveName(String name) async {
    final data = await load();
    data['name'] = name.trim();
    await LocalStore.write(LocalStore.profileKey, data);
  }

  static Future<void> record(String mode, String detail, int xp, {int streak = 0, int correct = 0, int attempts = 0}) async {
    final data = await load();
    data['xp'] = (data['xp'] as int) + xp;
    data['played'] = ((data['played'] as int?) ?? 0) + 1;
    data['bestScore'] = xp > ((data['bestScore'] as int?) ?? 0) ? xp : (data['bestScore'] as int?) ?? 0;
    data['bestStreak'] = streak > ((data['bestStreak'] as int?) ?? 0) ? streak : (data['bestStreak'] as int?) ?? 0;
    data['correct'] = ((data['correct'] as int?) ?? 0) + correct;
    data['attempts'] = ((data['attempts'] as int?) ?? 0) + attempts;
    final history = (data['history'] as List).cast<dynamic>();
    history.insert(0, {'mode': mode, 'detail': detail});
    data['history'] = history.take(20).toList();
    await LocalStore.write(LocalStore.profileKey, data);
  }

  static Future<void> clear() => LocalStore.write(LocalStore.profileKey, {'name': '', 'xp': 0, 'history': []});
}
