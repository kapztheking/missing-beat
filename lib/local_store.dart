import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'profile_store.dart';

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
    await ProfileStore.ensureLoaded();
    return ProfileStore.active.toJson();
  }

  static Future<void> saveName(String name) => ProfileStore.renameActive(name);

  static Future<void> record(String mode, String detail, int xp,
      {int streak = 0, int correct = 0, int attempts = 0, int level = 1}) async {
    await ProfileStore.record(mode, detail, xp,
        streak: streak, correct: correct, attempts: attempts, level: level);
  }

  static Future<void> clear() async {
    await ProfileStore.ensureLoaded();
    await ProfileStore.renameActive('Guest');
  }
}
