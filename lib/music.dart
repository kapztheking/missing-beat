import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'engine.dart';
import 'instrumental_service.dart';
import 'local_store.dart';
import 'lofi_music.dart';

/// Original looping grooves written for Missing Beat, plus optional Deezer
/// instrumental previews while a question is on screen.
class GameMusic {
  static final instance = GameMusic();
  static const lofiVolume = 0.28;
  static const previewVolume = 0.22;
  static const duckVolume = 0.10;

  AudioPlayer? _player;
  AudioPlayer? _preview;
  bool musicOn = true;
  bool sfxOn = true;
  bool _ready = false;
  String? _track;
  Uint8List? _groove;
  Uint8List? _rush;
  Timer? _duckTimer;
  bool _rushMode = false;
  bool _questionActive = false;
  bool _usingPreview = false;
  String? _previewUrl;
  String? _questionKey;
  String? _questionClue;
  String? _questionAnswer;
  String? _questionArtist;
  Song? _nextSong;
  String? _lookupKey;
  final InstrumentalRequests _requests = InstrumentalRequests();

  AudioPlayer get _audio => _player ??= AudioPlayer();
  AudioPlayer get _previewAudio => _preview ??= AudioPlayer();

  Future<void> prepare() async {
    if (_ready) return;
    try {
      await AudioPlayer.global.setAudioContext(AudioContext(
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
        android: AudioContextAndroid(
          isSpeakerphoneOn: true,
          stayAwake: false,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.game,
          audioFocus: AndroidAudioFocus.gain,
        ),
      ));
      await _audio.setReleaseMode(ReleaseMode.loop);
      await _audio.setVolume(lofiVolume);
      await _previewAudio.setReleaseMode(ReleaseMode.loop);
      await _previewAudio.setVolume(previewVolume);
      final prefs =
          await LocalStore.read('mb-audio', {'music': true, 'sfx': true});
      musicOn = prefs['music'] != false;
      sfxOn = prefs['sfx'] != false;
      _ready = true;
    } catch (_) {}
  }

  Future<void> _save() =>
      LocalStore.write('mb-audio', {'music': musicOn, 'sfx': sfxOn});

  Uint8List _loop({required bool rush}) {
    if (rush) {
      return _rush ??= LoFiMusic.wavBytes(rush: true);
    }
    return _groove ??= LoFiMusic.wavBytes(rush: false);
  }

  bool get _foreground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  /// Starts or swaps the loop. Call from a tap so iOS will allow sound.
  Future<void> play({bool rush = false}) async {
    _rushMode = rush;
    if (_questionActive) {
      await _playQuestionAudio();
      return;
    }
    await _playLofi(rush: rush);
  }

  Future<void> playMenu({bool rush = false}) async {
    _requests.cancel();
    _questionActive = false;
    _usingPreview = false;
    _previewUrl = null;
    _lookupKey = null;
    _questionKey = null;
    _questionClue = null;
    _questionAnswer = null;
    _questionArtist = null;
    _nextSong = null;
    _rushMode = rush;
    await _stopPreview();
    await _playLofi(rush: rush);
  }

  Future<void> playQuestion(
    Song song, {
    Song? next,
    bool rush = false,
  }) {
    return playQuestionParts(
      clue: song.clue,
      answer: song.answer,
      artist: song.artist,
      next: next,
      rush: rush,
    );
  }

  Future<void> playQuestionParts({
    required String clue,
    required String answer,
    required String artist,
    Song? next,
    bool rush = false,
  }) async {
    final key = '$artist|$clue|$answer';
    _rushMode = rush;
    _nextSong = next;
    InstrumentalService.prefetch(next);
    if (_questionActive && _questionKey == key) {
      if (!musicOn) return;
      if (_usingPreview && _previewUrl != null) {
        if (_preview?.state != PlayerState.playing && _foreground) {
          await _startPreview(_previewUrl!, _requests.generation);
        }
        return;
      }
      if (_lookupKey == key) return;
      if (_previewUrl == null && _audio.state == PlayerState.playing) return;
    }
    final token = _requests.start();
    _questionActive = true;
    _questionKey = key;
    _questionClue = clue;
    _questionAnswer = answer;
    _questionArtist = artist;
    _usingPreview = false;
    _previewUrl = null;
    _lookupKey = key;
    await _stopPreview();
    await _playLofi(rush: rush);
    if (!musicOn) return;
    String? url;
    try {
      url = await InstrumentalService.urlFor(
        clue: clue,
        answer: answer,
        artist: artist,
      );
    } catch (_) {
      url = null;
    }
    if (_lookupKey == key) _lookupKey = null;
    if (!_requests.isCurrent(token) || !_questionActive) return;
    if (url == null || url.isEmpty) {
      await _playLofi(rush: rush);
      return;
    }
    _previewUrl = url;
    await _startPreview(url, token);
  }

  Future<void> _playQuestionAudio() async {
    if (!_questionActive ||
        _questionClue == null ||
        _questionAnswer == null ||
        _questionArtist == null) {
      await _playLofi(rush: _rushMode);
      return;
    }
    await playQuestionParts(
      clue: _questionClue!,
      answer: _questionAnswer!,
      artist: _questionArtist!,
      next: _nextSong,
      rush: _rushMode,
    );
  }

  Future<void> _playLofi({required bool rush}) async {
    await prepare();
    if (!musicOn || !_ready) return;
    if (!_foreground) return;
    final next = rush ? 'lofi-rush' : 'lofi-groove';
    try {
      if (!_usingPreview &&
          _track == next &&
          _audio.state == PlayerState.playing) {
        await _audio.setVolume(lofiVolume);
        return;
      }
      _usingPreview = false;
      _track = next;
      await _audio.stop();
      await _audio.setReleaseMode(ReleaseMode.loop);
      await _audio.setVolume(lofiVolume);
      await _audio.play(BytesSource(_loop(rush: rush), mimeType: 'audio/wav'));
    } catch (_) {}
  }

  Future<void> _startPreview(String url, int token) async {
    await prepare();
    if (!musicOn ||
        !_ready ||
        !_requests.isCurrent(token) ||
        !_questionActive) {
      return;
    }
    if (!_foreground) return;
    try {
      await _duckLofiForPreview();
      if (!_requests.isCurrent(token) || !musicOn || !_questionActive) return;
      await _previewAudio.stop();
      await _previewAudio.setReleaseMode(ReleaseMode.loop);
      await _previewAudio.setVolume(previewVolume);
      await _previewAudio.play(UrlSource(url));
      if (!_requests.isCurrent(token) || !musicOn || !_questionActive) {
        await _stopPreview();
        return;
      }
      _usingPreview = true;
      await _audio.pause();
    } catch (_) {
      if (_requests.isCurrent(token) && _questionActive) {
        _usingPreview = false;
        _previewUrl = null;
        await _stopPreview();
        await _playLofi(rush: _rushMode);
      }
    }
  }

  Future<void> _duckLofiForPreview() async {
    try {
      await _audio.setVolume(0.12);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await _audio.setVolume(0.04);
    } catch (_) {}
  }

  Future<void> _stopPreview() async {
    try {
      await _preview?.stop();
    } catch (_) {}
  }

  Future<void> pause() async {
    try {
      await _player?.pause();
      await _preview?.pause();
    } catch (_) {}
  }

  Future<void> resume() async {
    if (!musicOn) return;
    if (!_foreground) return;
    try {
      if (_questionActive && _previewUrl != null) {
        if (_preview?.state == PlayerState.paused) {
          await _preview?.resume();
          _usingPreview = true;
          await _player?.pause();
          return;
        }
        await _startPreview(_previewUrl!, _requests.generation);
        return;
      }
      if (_questionActive) {
        await _playQuestionAudio();
        return;
      }
      if (_track == null) {
        await _playLofi(rush: _rushMode);
        return;
      }
      await _player?.resume();
    } catch (_) {}
  }

  Future<void> duck() async {
    if (!musicOn) return;
    try {
      if (_usingPreview && _preview != null) {
        await _preview!.setVolume(duckVolume);
        _duckTimer?.cancel();
        _duckTimer = Timer(const Duration(milliseconds: 350), () {
          if (musicOn && _usingPreview) _preview?.setVolume(previewVolume);
        });
        return;
      }
      if (_player == null) return;
      await _player!.setVolume(0.12);
      _duckTimer?.cancel();
      _duckTimer = Timer(const Duration(milliseconds: 350), () {
        if (musicOn && !_usingPreview) _player?.setVolume(lofiVolume);
      });
    } catch (_) {}
  }

  Future<void> toggleMusic({bool rush = false}) async {
    musicOn = !musicOn;
    _rushMode = rush;
    await _save();
    if (musicOn) {
      await play(rush: rush);
    } else {
      _requests.cancel();
      _lookupKey = null;
      await pause();
      await _stopPreview();
    }
  }

  Future<void> toggleSfx() async {
    sfxOn = !sfxOn;
    await _save();
  }

  @visibleForTesting
  void resetForTests() {
    musicOn = true;
    sfxOn = true;
    _ready = false;
    _track = null;
    _duckTimer?.cancel();
    _duckTimer = null;
    _rushMode = false;
    _questionActive = false;
    _usingPreview = false;
    _previewUrl = null;
    _questionKey = null;
    _questionClue = null;
    _questionAnswer = null;
    _questionArtist = null;
    _nextSong = null;
    _lookupKey = null;
    _requests.cancel();
  }
}
