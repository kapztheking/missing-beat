import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'artist_lookup.dart';

/// Looks up a portrait URL for a song artist. Tests replace [resolver].
class ArtistPhotos {
  static Future<String?> Function(String artist) resolver = lookupDeezer;
  static http.Client client = http.Client();
  static final Map<String, String?> _cache = {};
  static final Map<String, Future<String?>> _inflight = {};

  static String primaryArtist(String artist) {
    var value = artist.trim();
    value = value
        .split(RegExp(r'\s+(feat\.?|ft\.?|featuring)\s+', caseSensitive: false))
        .first
        .trim();
    if (value.contains(' & ')) {
      value = value.split(' & ').first.trim();
    }
    return value;
  }

  static Future<String?> urlFor(String artist) {
    final key = primaryArtist(artist).toLowerCase();
    if (key.isEmpty) return Future.value(null);
    if (_cache.containsKey(key)) return Future.value(_cache[key]);
    return _inflight.putIfAbsent(key, () async {
      try {
        final url = await resolver(artist);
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

  static void prefetch(String? artist) {
    if (artist == null || artist.trim().isEmpty) return;
    unawaited(urlFor(artist));
  }

  static void resetForTests(
      {Future<String?> Function(String artist)? resolver}) {
    _cache.clear();
    _inflight.clear();
    ArtistPhotos.resolver = resolver ?? ((_) async => null);
  }

  static Future<String?> lookupDeezer(String artist) {
    return lookupDeezerArtistPhoto(primaryArtist(artist), client: client);
  }
}

class ArtistBackdrop extends StatefulWidget {
  final String artist;
  final String? nextArtist;
  const ArtistBackdrop({super.key, required this.artist, this.nextArtist});

  @override
  State<ArtistBackdrop> createState() => _ArtistBackdropState();
}

class _ArtistBackdropState extends State<ArtistBackdrop> {
  String? _url;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ArtistBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artist != widget.artist ||
        oldWidget.nextArtist != widget.nextArtist) {
      _load();
    }
  }

  Future<void> _load() async {
    final token = ++_token;
    ArtistPhotos.prefetch(widget.nextArtist);
    final url = await ArtistPhotos.urlFor(widget.artist);
    if (!mounted || token != _token) return;
    setState(() => _url = url);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: const ValueKey('artist-background'),
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1.15,
              colors: [Color(0xff43217b), Color(0xff100b25)],
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: _url == null
              ? const SizedBox.expand(key: ValueKey('artist-fallback'))
              : Image.network(
                  _url!,
                  key: ValueKey('artist-photo-$_url'),
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) =>
                      const SizedBox.expand(key: ValueKey('artist-fallback')),
                ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xcc100b25),
                Color(0x99100b25),
                Color(0xe6100b25),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
