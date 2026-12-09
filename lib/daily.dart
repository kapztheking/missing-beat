import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'config.dart';
import 'daily_logic.dart';
import 'engine.dart';
import 'local_store.dart';
import 'profile.dart';

class DailyPage extends StatefulWidget {
  const DailyPage({super.key});
  @override State<DailyPage> createState() => _DailyPageState();
}

class _DailyPageState extends State<DailyPage> {
  final answer = TextEditingController();
  HttpClient? client;
  Map<String, dynamic>? data;
  List<Song> deck = [];
  bool busy = false;
  String message = '';
  bool revealed = false;
  String revealedAnswer = '';

  @override void initState() {
    super.initState();
    if (gameApiEnabled) client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    load();
  }

  Future<Map<String, dynamic>> call([Map<String, dynamic>? body]) async {
    final token = await Identity.token();
    if (token == null) throw Exception('Register in Profile first');
    final req = await client!.openUrl(body == null ? 'GET' : 'POST', Uri.parse('$gameApi/daily')).timeout(const Duration(seconds: 6));
    req.headers.set('Authorization', 'Bearer $token');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close().timeout(const Duration(seconds: 6));
    final result = jsonDecode(await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 6))) as Map<String, dynamic>;
    if (res.statusCode >= 400) throw Exception(result['error']);
    return result;
  }

  Future<void> load({bool submit = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (gameApiEnabled) {
        if (submit) {
          final result = await call({'index': data!['index'], 'answer': answer.text});
          message = result['correct'] == true ? 'Correct!' : 'Not quite!';
          answer.clear();
        }
        final next = await call();
        if (mounted) setState(() => data = next);
      } else {
        await loadLocal(submit: submit);
      }
    } catch (e) {
      if (mounted) setState(() => message = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> loadLocal({required bool submit}) async {
    deck = dailySongs();
    final day = utcDay();
    final saved = await LocalStore.read(LocalStore.dailyKey, {'day': day, 'index': 0, 'score': 0});
    if (saved['day'] != day) {
      saved['day'] = day;
      saved['index'] = 0;
      saved['score'] = 0;
    }
    var index = saved['index'] is int ? saved['index'] as int : 0;
    var score = saved['score'] is int ? saved['score'] as int : 0;
    if (submit && !revealed && index < deck.length) {
      final song = deck[index];
      final correct = answer.text.trim().toLowerCase() == song.answer.toLowerCase();
      if (correct) {
        score += 1;
        await LocalProfile.record('Daily', '$score/5 · $day', 100);
      }
      index += 1;
      saved['index'] = index;
      saved['score'] = score;
      await LocalStore.write(LocalStore.dailyKey, saved);
      revealed = true;
      revealedAnswer = song.answer;
      message = correct ? 'Correct! +100' : 'Answer: ${song.answer}';
      answer.clear();
    }
    data = {
      'day': day,
      'index': index,
      'score': score,
      'question': (!revealed && index < deck.length) ? {'clue': deck[index].clue, 'artist': deck[index].artist, 'category': deck[index].category} : null,
    };
    if (mounted) setState(() {});
  }

  void nextLocal() {
    revealed = false;
    revealedAnswer = '';
    message = '';
    load();
  }

  @override void dispose() {
    client?.close(force: true);
    answer.dispose();
    super.dispose();
  }

  @override Widget build(BuildContext context) {
    final q = data?['question'];
    final done = data != null && q == null && !revealed;
    return Scaffold(
      appBar: AppBar(title: const Text('Daily challenge')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        const Text('Five songs. One challenge every day.', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        if (!gameApiEnabled) const Text('Played on this iPhone. Resets at midnight UTC.'),
        if (data != null) ...[
          Text('${data!['day']} • Score ${data!['score']}/5'),
          if (q != null) ...[
            Text('Question ${(data!['index'] as int) + 1}/5'),
            Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
              Text(q['clue'], style: const TextStyle(fontSize: 28)),
              Text(q['artist']),
            ]))),
            TextField(controller: answer, decoration: const InputDecoration(labelText: 'Missing word'), onSubmitted: (_) => load(submit: true)),
            FilledButton(onPressed: busy ? null : () => load(submit: true), child: const Text('Submit')),
          ] else if (revealed) ...[
            Text(message),
            FilledButton(onPressed: nextLocal, child: Text((data!['index'] as int) >= 5 ? 'See result' : 'Next')),
          ] else if (done)
            const Text('Challenge complete! Come back tomorrow.'),
        ],
        Text(revealed ? '' : message),
        if (busy) const LinearProgressIndicator(),
        if (gameApiEnabled) TextButton(onPressed: busy ? null : () => load(), child: const Text('Refresh')),
      ]),
    );
  }
}
