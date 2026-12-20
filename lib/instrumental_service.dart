import 'dart:async';

import 'package:http/http.dart' as http;

import 'artist_photos.dart';
import 'engine.dart';
import 'instrumental_lookup.dart';

/// Reconstructs a puzzle's full song title from the clue blank and answer.
String fullSongTitle(String clue, String answer) {
  var title = clue.replaceAll('___', answer.trim());
  title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  title = title.replaceAll(RegExp(r'\s*-\s+'), '-');
  title = title.replaceAll(RegExp(r'\s+-\s*'), '-');
  title = title.replaceAll(RegExp(r'\s+,'), ',');
  return title;
}

String normalizeMusicText(String value) {
  var text = value.toLowerCase();
  text = text.replaceAll(RegExp(r'[’‘`]'), "'");
  text = text.replaceAll('&', ' and ');
  text = text.replaceAll(RegExp(r"[^a-z0-9\s']"), ' ');
  text = text.replaceAll("'", '');
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

const _stopwords = {
  'a',
  'an',
  'the',
  'of',
  'and',
  'or',
  'to',
  'in',
  'on',
  'at',
  'for',
  'with',
  'from',
  'by',
};

const _instrumentalIndicators = [
  'instrumental',
  'karaoke',
  'backing track',
  'minus one',
  'minus-one',
  'no vocals',
  'no vocal',
  'piano version',
  'acoustic instrumental',
  'guitar tribute',
];

const _vocalRejects = [
  'with vocals',
  'with vocal',
  'lead vocal',
  'lead vocals',
  'vocal version',
  'vocals version',
  'guide vocal',
  'guide vocals',
];

const _karaokeProducers = [
  'karaoke',
  'zoom karaoke',
  'party tyme',
  'ameritz',
  'stingray',
  'karaoke channel',
  'sing karaoke',
  'starlite karaoke',
  'karaoke jam',
  'sunfly',
  'easy karaoke',
  'vocal star',
  'hit crew',
  'piano tribute',
  'vitamin string',
  'midnite string',
  'rockabye baby',
  'mr entertainer',
  'mr. entertainer',
  'backing business',
  'sing2piano',
  'pristine karaoke',
];

class DeezerTrackHit {
  final String title;
  final String artist;
  final String album;
  final String preview;

  const DeezerTrackHit({
    required this.title,
    required this.artist,
    required this.album,
    required this.preview,
  });
}

List<DeezerTrackHit> tracksFromDeezerPayload(Object? decoded) {
  if (decoded is! Map) return const [];
  final data = decoded['data'];
  if (data is! List) return const [];
  final hits = <DeezerTrackHit>[];
  for (final item in data) {
    if (item is! Map) continue;
    final map = Map<String, dynamic>.from(item);
    final artist = map['artist'];
    final album = map['album'];
    hits.add(DeezerTrackHit(
      title: '${map['title'] ?? ''}',
      artist: artist is Map ? '${artist['name'] ?? ''}' : '',
      album: album is Map ? '${album['title'] ?? ''}' : '',
      preview: '${map['preview'] ?? ''}',
    ));
  }
  return hits;
}

bool _containsIndicator(String haystack) {
  final text = haystack.toLowerCase();
  return _instrumentalIndicators.any(text.contains);
}

bool _looksVocal(String haystack) {
  final text = haystack.toLowerCase();
  if (_vocalRejects.any(text.contains)) return true;
  if (text.contains('vocal cover') || text.contains('cover with vocal')) {
    return true;
  }
  return false;
}

bool titleMatchesSong(String trackTitle, String fullTitle) {
  final song = normalizeMusicText(fullTitle);
  if (song.isEmpty) return false;
  var track = normalizeMusicText(trackTitle);
  for (final indicator in _instrumentalIndicators) {
    track = track.replaceAll(indicator, ' ');
  }
  track = track.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (track.contains(song) || normalizeMusicText(trackTitle).contains(song)) {
    return true;
  }
  final tokens = song
      .split(' ')
      .where((token) => token.isNotEmpty && !_stopwords.contains(token))
      .toList();
  if (tokens.isEmpty) return false;
  final haystack = ' ${normalizeMusicText(trackTitle)} ';
  return tokens.every((token) => haystack.contains(' $token '));
}

bool _mentionsArtist(DeezerTrackHit hit, String artist) {
  final needle = normalizeMusicText(ArtistPhotos.primaryArtist(artist));
  if (needle.isEmpty) return false;
  final haystack =
      normalizeMusicText('${hit.title} ${hit.artist} ${hit.album}');
  return haystack.contains(needle);
}

bool _knownProducer(DeezerTrackHit hit) {
  final haystack = '${hit.artist} ${hit.album} ${hit.title}'.toLowerCase();
  return _karaokeProducers.any(haystack.contains);
}

int _scoreHit(DeezerTrackHit hit, String fullTitle, String artist) {
  var score = 0;
  if (_mentionsArtist(hit, artist)) score += 8;
  final tokens = normalizeMusicText(fullTitle)
      .split(' ')
      .where((token) => token.isNotEmpty && !_stopwords.contains(token))
      .toList();
  if (_knownProducer(hit) && tokens.length >= 2) score += 4;
  if (_containsIndicator(hit.title)) score += 3;
  if (normalizeMusicText(hit.title).startsWith(normalizeMusicText(fullTitle))) {
    score += 2;
  }
  return score;
}

/// Picks a clean instrumental/karaoke preview. Never returns a vocal track.
DeezerTrackHit? pickInstrumentalTrack(
  List<DeezerTrackHit> tracks, {
  required String fullTitle,
  required String artist,
}) {
  DeezerTrackHit? best;
  var bestScore = -1;
  for (final hit in tracks) {
    if (!hit.preview.startsWith('https://')) continue;
    final labeled = '${hit.title} ${hit.artist} ${hit.album}';
    if (!_containsIndicator(labeled)) continue;
    if (_looksVocal(labeled)) continue;
    if (!titleMatchesSong(hit.title, fullTitle)) continue;
    final score = _scoreHit(hit, fullTitle, artist);
    if (score > bestScore) {
      best = hit;
      bestScore = score;
    }
  }
  return best;
}

Song? catalogSongFor({required String clue, required String artist}) {
  for (final song in songs) {
    if (song.clue == clue && song.artist == artist) return song;
  }
  return null;
}

/// Looks up a Deezer instrumental preview URL. Tests replace [searcher].
class InstrumentalService {
  static Future<Object?> Function(String query) searcher = lookupDeezerTracks;
  static http.Client client = http.Client();
  static final Map<String, String?> _cache = {};
  static final Map<String, Future<String?>> _inflight = {};

  static String cacheKey(String fullTitle, String artist) =>
      '${fullTitle.trim()}|${artist.trim()}';

  static Future<String?> urlForSong(Song song) =>
      urlFor(clue: song.clue, answer: song.answer, artist: song.artist);

  static Future<String?> urlFor({
    required String clue,
    required String answer,
    required String artist,
  }) {
    final title = fullSongTitle(clue, answer);
    final key = cacheKey(title, artist);
    if (title.isEmpty || artist.trim().isEmpty) return Future.value(null);
    if (_cache.containsKey(key)) return Future.value(_cache[key]);
    return _inflight.putIfAbsent(key, () async {
      try {
        final url = await _lookup(title, artist);
        _cache[key] = url;
        return url;
      } catch (_) {
        _cache[key] = null;
        return null;
      } finally {
        _inflight.remove(key);
      }
    });
  }

  static Future<String?> _lookup(String fullTitle, String artist) async {
    final primary = '$fullTitle $artist instrumental';
    final first = pickInstrumentalTrack(
      tracksFromDeezerPayload(await searcher(primary)),
      fullTitle: fullTitle,
      artist: artist,
    );
    if (first != null) return first.preview;
    final fallback = '$fullTitle $artist karaoke';
    final second = pickInstrumentalTrack(
      tracksFromDeezerPayload(await searcher(fallback)),
      fullTitle: fullTitle,
      artist: artist,
    );
    return second?.preview;
  }

  static void prefetch(Song? song) {
    if (song == null) return;
    unawaited(urlForSong(song));
  }

  static void prefetchQuestion({
    String? clue,
    String? answer,
    String? artist,
  }) {
    if (clue == null || answer == null || artist == null) return;
    unawaited(urlFor(clue: clue, answer: answer, artist: artist));
  }

  static Future<Object?> lookupDeezerTracks(String query) {
    return searchDeezerTracks(query, client: client);
  }

  static void resetForTests(
      {Future<Object?> Function(String query)? searcher}) {
    _cache.clear();
    _inflight.clear();
    InstrumentalService.searcher = searcher ?? ((_) async => null);
  }
}

/// Drops stale Deezer lookups when the player has already moved on.
class InstrumentalRequests {
  int _generation = 0;

  int start() => ++_generation;

  void cancel() {
    _generation++;
  }

  bool isCurrent(int token) => token == _generation;

  int get generation => _generation;
}
