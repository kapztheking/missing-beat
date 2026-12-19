import 'dart:async';
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:js' as js;

import 'package:http/http.dart' as http;

int _jsonpSeq = 0;

Future<String?> lookupDeezerArtistPhoto(String query,
    {http.Client? client}) async {
  if (query.isEmpty) return null;
  final callback = 'mbDeezer${_jsonpSeq++}';
  final completer = Completer<String?>();
  late html.ScriptElement script;

  void finish(String? value) {
    if (!completer.isCompleted) completer.complete(value);
    script.remove();
    js.context.deleteProperty(callback);
  }

  js.context[callback] = (dynamic payload) {
    try {
      final encoded =
          js.context['JSON'].callMethod('stringify', [payload]) as String;
      finish(pictureFromDeezerPayload(jsonDecode(encoded)));
    } catch (_) {
      finish(null);
    }
  };

  script = html.ScriptElement()
    ..src = Uri.https('api.deezer.com', '/search/artist', {
      'q': query,
      'limit': '1',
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

String? pictureFromDeezerPayload(Object? decoded) {
  if (decoded is! Map) return null;
  final data = decoded['data'];
  if (data is! List || data.isEmpty || data.first is! Map) return null;
  final first = Map<String, dynamic>.from(data.first as Map);
  final picture = (first['picture_xl'] ??
      first['picture_big'] ??
      first['picture_medium']) as String?;
  if (picture == null || picture.isEmpty) return null;
  return picture;
}
