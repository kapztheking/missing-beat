import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'config.dart';
import 'profile_store.dart';

class Identity {
  static const storage = FlutterSecureStorage();
  static const base = gameApi;
  static Future<String?> token() => storage.read(key: 'profile:$base');
  static Future<Map<String, dynamic>> request(String path,
      {Map<String, dynamic>? body}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client
          .openUrl(body == null ? 'GET' : 'POST', Uri.parse('$base$path'))
          .timeout(const Duration(seconds: 8));
      final t = await token();
      if (t != null) req.headers.set('Authorization', 'Bearer $t');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close().timeout(const Duration(seconds: 8));
      final data = jsonDecode(
              await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 8)))
          as Map<String, dynamic>;
      if (res.statusCode >= 400) throw Exception(data['error']);
      return data;
    } finally {
      client.close(force: true);
    }
  }
}

String _accuracy(PlayerProfile profile) {
  if (profile.attempts == 0) return '–';
  return '${(100 * profile.correct / profile.attempts).round()}%';
}

Future<void> showProfileSheet(BuildContext context) async {
  await ProfileStore.ensureLoaded();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xff1a1233),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const ProfileSheet(),
  );
}

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({super.key});
  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  final name = TextEditingController();
  String error = '';

  @override
  void initState() {
    super.initState();
    name.text = ProfileStore.active.name;
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final trimmed = name.text.trim();
    if (!isValidProfileName(trimmed)) {
      setState(() => error = 'Use 1–24 letters, numbers, or spaces.');
      return;
    }
    if (ProfileStore.active.hasName) {
      await ProfileStore.renameActive(trimmed);
    } else {
      await ProfileStore.create(trimmed);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addProfile() async {
    final trimmed = name.text.trim();
    if (!isValidProfileName(trimmed)) {
      setState(() => error = 'Use 1–24 letters, numbers, or spaces.');
      return;
    }
    await ProfileStore.create(trimmed);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final active = ProfileStore.active;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + inset),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Who’s playing?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text(
              'Save a name so friends and family can keep their own high scores on this phone.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('profile-name-field'),
              controller: name,
              maxLength: 24,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Your name',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _saveName(),
            ),
            if (error.isNotEmpty)
              Text(error, style: const TextStyle(color: Color(0xffffb4c8))),
            FilledButton(
              key: const ValueKey('profile-save'),
              onPressed: _saveName,
              child: Text(active.hasName ? 'Save name' : 'Start playing as this name'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const ValueKey('profile-add'),
              onPressed: _addProfile,
              child: const Text('Add another player'),
            ),
            const SizedBox(height: 16),
            Text('High scores · ${active.displayName}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            Text('Overall best ${active.bestScore} · highest level ${active.bestLevel}'),
            Text('Rush ${active.bestRush} · Solo ${active.bestSolo} · Hangman ${active.bestHangman}'),
            const SizedBox(height: 12),
            const Text('Players on this phone',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            for (final profile in ProfileStore.profiles)
              ListTile(
                key: ValueKey('profile-switch-${profile.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(profile.displayName),
                subtitle: Text(
                    'Best ${profile.bestScore} · Level ${profile.bestLevel}'),
                trailing: profile.id == active.id
                    ? const Text('Playing')
                    : const Text('Switch'),
                onTap: () async {
                  await ProfileStore.switchTo(profile.id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final name = TextEditingController();
  Map<String, dynamic>? profile;
  List<dynamic> leaders = [], history = [];
  bool busy = false, registered = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    if (gameApiEnabled) {
      load();
    } else {
      loadLocal();
    }
  }

  Future<void> loadLocal() async {
    await ProfileStore.ensureLoaded();
    if (!mounted) return;
    final active = ProfileStore.active;
    setState(() {
      profile = active.toJson();
      history = active.history;
      registered = active.hasName;
      name.text = active.name;
    });
  }

  Future<void> saveLocal() async {
    final trimmed = name.text.trim();
    if (!isValidProfileName(trimmed)) {
      setState(() => error = 'Use 1–24 letters, numbers, or spaces.');
      return;
    }
    if (ProfileStore.active.hasName) {
      await ProfileStore.renameActive(trimmed);
    } else {
      await ProfileStore.create(trimmed);
    }
    await loadLocal();
    if (mounted) setState(() => error = 'Saved on this phone.');
  }

  Future<void> load({bool create = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (create) {
        final d = await Identity.request('/profiles', body: {'name': name.text.trim()});
        await Identity.storage
            .write(key: 'profile:${Identity.base}', value: d['token'] as String);
      }
      final has = await Identity.token() != null;
      final me = has ? await Identity.request('/me') : null;
      final board = await Identity.request('/leaderboard');
      if (mounted) {
        setState(() {
          registered = has;
          profile = me?['profile'];
          history = me?['history'] ?? [];
          leaders = board['players'];
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deleteAccount() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Delete account?'),
                content: const Text(
                    'Your profile, ranking and match history will be removed.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete'))
                ]));
    if (confirmed != true || !mounted) return;
    try {
      await Identity.request('/account/delete', body: {'confirm': true});
      await Identity.storage.delete(key: 'profile:${Identity.base}');
      if (mounted) {
        setState(() {
          registered = false;
          profile = null;
          history = [];
        });
      }
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!gameApiEnabled) {
      final active = ProfileStore.active;
      return Scaffold(
        appBar: AppBar(title: const Text('Player profile')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('Saved on this phone. Ranked play is coming soon.'),
          if (error.isNotEmpty) Text(error),
          TextField(
              controller: name,
              maxLength: 24,
              decoration: const InputDecoration(labelText: 'Nickname')),
          FilledButton(onPressed: saveLocal, child: const Text('Save')),
          const SizedBox(height: 12),
          Text('${active.displayName} • ${active.xp} points',
              style: const TextStyle(fontSize: 26)),
          Text(
              'Best score ${active.bestScore} · highest level ${active.bestLevel}'),
          Text(
              'Rush ${active.bestRush} · Solo ${active.bestSolo} · Hangman ${active.bestHangman}'),
          Text('Games ${active.played} · accuracy ${_accuracy(active)}'),
          const SizedBox(height: 12),
          const Text('Players on this phone',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          for (final other in ProfileStore.profiles)
            ListTile(
              title: Text(other.displayName),
              subtitle: Text('Best ${other.bestScore}'),
              trailing: other.id == active.id ? const Text('Playing') : null,
              onTap: () async {
                await ProfileStore.switchTo(other.id);
                await loadLocal();
              },
            ),
          const SizedBox(height: 12),
          const Text('Recent games',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          for (final m in history.take(8))
            Text('${m['mode'] ?? 'Game'} · ${m['detail'] ?? ''}'),
          const SizedBox(height: 24),
          const Text('Leaderboard · coming soon', style: TextStyle(fontSize: 20)),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Player profile'), actions: [
        IconButton(
            onPressed: busy ? null : () => load(), icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error.isNotEmpty) Text(error),
        if (!registered) ...[
          const Text('Create your player profile'),
          TextField(
              controller: name,
              maxLength: 24,
              decoration: const InputDecoration(labelText: 'Player name')),
          FilledButton(
              onPressed: busy ? null : () => load(create: true),
              child: const Text('Register'))
        ],
        if (profile != null && registered) ...[
          Text('${profile!['name']} • ${profile!['division']}',
              style: const TextStyle(fontSize: 26)),
          Text(
              '${profile!['xp']} XP • ${profile!['wins']} wins • ${profile!['losses']} losses'),
          Text('Recent matches: ${history.length}'),
          TextButton(
              onPressed: busy ? null : deleteAccount,
              child: const Text('Delete account')),
          for (final m in history.take(5))
            Text('Score: ${(m['scores'] as List?)?.join(' – ') ?? ''}')
        ],
        const SizedBox(height: 24),
        const Text('Global leaderboard',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        for (var i = 0; i < leaders.length; i++)
          ListTile(
              leading: Text('${i + 1}'),
              title: Text('${leaders[i]['name']}'),
              subtitle: Text('${leaders[i]['division']}'),
              trailing: Text('${leaders[i]['xp']} XP'))
      ]),
    );
  }
}
