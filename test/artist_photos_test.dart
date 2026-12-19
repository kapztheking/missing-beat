import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/artist_photos.dart';

void main() {
  setUp(() {
    ArtistPhotos.resetForTests();
  });

  test('primary artist strips featured credits', () {
    expect(ArtistPhotos.primaryArtist('Mark Ronson ft. Bruno Mars'),
        'Mark Ronson');
    expect(ArtistPhotos.primaryArtist('Jay-Z feat. Alicia Keys'), 'Jay-Z');
    expect(ArtistPhotos.primaryArtist('Lady Gaga featuring Ariana Grande'),
        'Lady Gaga');
    expect(ArtistPhotos.primaryArtist('Simon & Garfunkel'), 'Simon');
    expect(
        ArtistPhotos.primaryArtist('Sabrina Carpenter'), 'Sabrina Carpenter');
  });

  test('artist photo lookup is cached and failures stay quiet', () async {
    var calls = 0;
    ArtistPhotos.resetForTests(resolver: (artist) async {
      calls += 1;
      if (artist.contains('Missing')) return null;
      return 'https://example.invalid/${ArtistPhotos.primaryArtist(artist)}.jpg';
    });

    expect(await ArtistPhotos.urlFor('Sabrina Carpenter'),
        'https://example.invalid/Sabrina Carpenter.jpg');
    expect(await ArtistPhotos.urlFor('Sabrina Carpenter ft. Sample'),
        'https://example.invalid/Sabrina Carpenter.jpg');
    expect(calls, 1);
    expect(await ArtistPhotos.urlFor('Missing Artist'), isNull);
    expect(await ArtistPhotos.urlFor('Missing Artist'), isNull);
    expect(calls, 2);
  });

  test('lookup errors fall back to no photo', () async {
    ArtistPhotos.resetForTests(
        resolver: (_) async => throw Exception('offline'));
    expect(await ArtistPhotos.urlFor('Adele'), isNull);
  });
}
