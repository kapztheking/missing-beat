import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/instrumental_service.dart';

Map<String, dynamic> payload(List<Map<String, dynamic>> tracks) => {
      'data': tracks,
    };

Map<String, dynamic> track({
  required String title,
  required String artist,
  required String album,
  String preview = 'https://cdn.example.invalid/preview.mp3',
}) =>
    {
      'title': title,
      'preview': preview,
      'artist': {'name': artist},
      'album': {'title': album},
    };

void main() {
  setUp(() {
    InstrumentalService.resetForTests();
  });

  test('full song title reconstruction fills the blank cleanly', () {
    expect(fullSongTitle('Sweet ___', 'Caroline'), 'Sweet Caroline');
    expect(fullSongTitle('___ Jude', 'Hey'), 'Hey Jude');
    expect(
        fullSongTitle('...Baby One More ___', 'Time'), '...Baby One More Time');
    expect(fullSongTitle('Wake Me Up Before You Go- ___', 'Go'),
        'Wake Me Up Before You Go-Go');
    expect(fullSongTitle('Anti- ___', 'Hero'), 'Anti-Hero');
    expect(fullSongTitle('Livin’ on a ___', 'Prayer'), 'Livin’ on a Prayer');
    expect(fullSongTitle('  Sweet   ___  ', ' Caroline '), 'Sweet Caroline');
  });

  test('strict matching accepts instrumentals and karaoke backing tracks', () {
    final instrumental = pickInstrumentalTrack(
      tracksFromDeezerPayload(payload([
        track(
          title: 'Sweet Caroline',
          artist: 'Neil Diamond',
          album: 'Sweet Caroline',
        ),
        track(
          title: 'Sweet Caroline (Instrumental)',
          artist: 'The Weeknd',
          album: 'Covers',
        ),
        track(
          title: 'Sweet Caroline - Instrumental Cover',
          artist: 'Gary Tesca Orchestra',
          album: 'The World Of Neil Diamond',
        ),
      ])),
      fullTitle: 'Sweet Caroline',
      artist: 'Neil Diamond',
    );
    expect(instrumental?.title, 'Sweet Caroline - Instrumental Cover');

    final karaoke = pickInstrumentalTrack(
      tracksFromDeezerPayload(payload([
        track(
          title:
              'Sweet Caroline (Karaoke Version) [Originally Performed By Neil Diamond]',
          artist: 'Zoom Karaoke',
          album: 'Zoom Karaoke Party, Vol. 16',
        ),
      ])),
      fullTitle: 'Sweet Caroline',
      artist: 'Neil Diamond',
    );
    expect(karaoke, isNotNull);
    expect(karaoke!.preview, startsWith('https://'));
  });

  test(
      'strict matching rejects vocals, with-vocals tracks, and unrelated titles',
      () {
    expect(
      pickInstrumentalTrack(
        tracksFromDeezerPayload(payload([
          track(
            title: 'Sweet Caroline',
            artist: 'Neil Diamond',
            album: 'All-Time Greatest Hits',
          ),
        ])),
        fullTitle: 'Sweet Caroline',
        artist: 'Neil Diamond',
      ),
      isNull,
    );

    expect(
      pickInstrumentalTrack(
        tracksFromDeezerPayload(payload([
          track(
            title: 'Sweet Caroline (Karaoke Version with Vocals)',
            artist: 'Zoom Karaoke',
            album: 'Karaoke Hits',
          ),
          track(
            title: 'Sweet Caroline (Instrumental) Lead Vocal',
            artist: 'Studio Band',
            album: 'Backing Tracks',
          ),
          track(
            title: 'Sweet Caroline Vocal Version',
            artist: 'Cover Band',
            album: 'Karaoke Instrumentals',
          ),
        ])),
        fullTitle: 'Sweet Caroline',
        artist: 'Neil Diamond',
      ),
      isNull,
    );

    expect(
      pickInstrumentalTrack(
        tracksFromDeezerPayload(payload([
          track(
            title: 'Hello Again',
            artist: 'Starlite Karaoke',
            album: 'Sweet Caroline Karaoke (Karaoke Versions)',
          ),
          track(
            title: 'Dancing Queen (Instrumental)',
            artist: 'Karaoke Band',
            album: 'ABBA Karaoke',
          ),
        ])),
        fullTitle: 'Sweet Caroline',
        artist: 'Neil Diamond',
      ),
      isNull,
    );

    expect(
      pickInstrumentalTrack(
        tracksFromDeezerPayload(payload([
          track(
            title: 'Sweet Caroline (Instrumental)',
            artist: 'Studio Band',
            album: 'Instrumentals',
            preview: '',
          ),
          track(
            title: 'Sweet Caroline (Instrumental)',
            artist: 'Studio Band',
            album: 'Instrumentals',
            preview: 'http://cdn.example.invalid/preview.mp3',
          ),
        ])),
        fullTitle: 'Sweet Caroline',
        artist: 'Neil Diamond',
      ),
      isNull,
    );
  });

  test('lookup caches hits and negative misses, and falls back to karaoke',
      () async {
    final queries = <String>[];
    InstrumentalService.resetForTests(searcher: (query) async {
      queries.add(query);
      if (query.contains('Missing Song')) return payload([]);
      if (query.contains('instrumental')) {
        return payload([
          track(
            title: 'Sweet Caroline',
            artist: 'Neil Diamond',
            album: 'Hits',
          ),
        ]);
      }
      return payload([
        track(
          title:
              'Sweet Caroline (Karaoke Version) [Originally Performed by Neil Diamond]',
          artist: 'Karaoke Jam Band',
          album: 'Karaoke Dynamite',
        ),
      ]);
    });

    final first = await InstrumentalService.urlFor(
      clue: 'Sweet ___',
      answer: 'Caroline',
      artist: 'Neil Diamond',
    );
    expect(first, 'https://cdn.example.invalid/preview.mp3');
    expect(queries, [
      'Sweet Caroline Neil Diamond instrumental',
      'Sweet Caroline Neil Diamond karaoke',
    ]);

    final cached = await InstrumentalService.urlFor(
      clue: 'Sweet ___',
      answer: 'Caroline',
      artist: 'Neil Diamond',
    );
    expect(cached, first);
    expect(queries, hasLength(2));

    expect(
      await InstrumentalService.urlFor(
        clue: 'Missing ___',
        answer: 'Song',
        artist: 'Nobody',
      ),
      isNull,
    );
    expect(
      await InstrumentalService.urlFor(
        clue: 'Missing ___',
        answer: 'Song',
        artist: 'Nobody',
      ),
      isNull,
    );
    expect(
        queries.where((query) => query.contains('Missing Song')), hasLength(2));
  });

  test('stale lookups are ignored after the question changes', () async {
    final requests = InstrumentalRequests();
    final delayed = Completer<Object?>();
    InstrumentalService.resetForTests(searcher: (query) async {
      if (query.contains('Sweet Caroline')) return delayed.future;
      return payload([
        track(
          title: 'Blinding Lights (Instrumental)',
          artist: 'The Weeknd',
          album: 'Blinding Lights (Instrumental)',
          preview: 'https://cdn.example.invalid/blinding.mp3',
        ),
      ]);
    });

    final firstToken = requests.start();
    final firstLookup = InstrumentalService.urlFor(
      clue: 'Sweet ___',
      answer: 'Caroline',
      artist: 'Neil Diamond',
    );

    final secondToken = requests.start();
    final second = await InstrumentalService.urlFor(
      clue: 'Blinding ___',
      answer: 'Lights',
      artist: 'The Weeknd',
    );
    expect(requests.isCurrent(secondToken), isTrue);
    expect(second, 'https://cdn.example.invalid/blinding.mp3');

    delayed.complete(payload([
      track(
        title: 'Sweet Caroline (Instrumental)',
        artist: 'Neil Diamond',
        album: 'Instrumentals',
        preview: 'https://cdn.example.invalid/sweet.mp3',
      ),
    ]));
    final stale = await firstLookup;
    expect(stale, 'https://cdn.example.invalid/sweet.mp3');
    expect(requests.isCurrent(firstToken), isFalse);

    requests.cancel();
    expect(requests.isCurrent(secondToken), isFalse);
  });

  test('lookup errors stay quiet and cache the miss', () async {
    var calls = 0;
    InstrumentalService.resetForTests(searcher: (_) async {
      calls += 1;
      throw Exception('offline');
    });
    expect(
      await InstrumentalService.urlFor(
        clue: 'Sweet ___',
        answer: 'Caroline',
        artist: 'Neil Diamond',
      ),
      isNull,
    );
    expect(
      await InstrumentalService.urlFor(
        clue: 'Sweet ___',
        answer: 'Caroline',
        artist: 'Neil Diamond',
      ),
      isNull,
    );
    expect(calls, 1);
  });
}
