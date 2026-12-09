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

  static Future<void> record(String mode, String detail, int xp) async {
    final data = await load();
    data['xp'] = (data['xp'] as int) + xp;
    final history = (data['history'] as List).cast<dynamic>();
    history.insert(0, {'mode': mode, 'detail': detail});
    data['history'] = history.take(20).toList();
    await LocalStore.write(LocalStore.profileKey, data);
  }

  static Future<void> clear() => LocalStore.write(LocalStore.profileKey, {'name': '', 'xp': 0, 'history': []});
}
