import 'dart:async';
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:js' as js;

import 'package:http/http.dart' as http;

int _jsonpSeq = 0;

Future<Object?> searchDeezerTracks(String query, {http.Client? client}) async {
  if (query.trim().isEmpty) return null;
  final callback = 'mbDeezerTrack${_jsonpSeq++}';
  final completer = Completer<Object?>();
  late html.ScriptElement script;

  void finish(Object? value) {
    if (!completer.isCompleted) completer.complete(value);
    script.remove();
    js.context.deleteProperty(callback);
  }

  js.context[callback] = (dynamic payload) {
    try {
      final encoded =
          js.context['JSON'].callMethod('stringify', [payload]) as String;
      finish(jsonDecode(encoded));
    } catch (_) {
      finish(null);
    }
  };

  script = html.ScriptElement()
    ..src = Uri.https('api.deezer.com', '/search', {
      'q': query,
      'limit': '8',
      'output': 'jsonp',
      'callback': callback,
    }).toString()
    ..onError.listen((_) => finish(null));
  html.document.body?.append(script);

  return completer.future.timeout(const Duration(seconds: 4), onTimeout: () {
    finish(null);
    return null;
  });
}
