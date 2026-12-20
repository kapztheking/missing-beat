import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'local_store.dart';
import 'lofi_music.dart';

/// Original looping grooves written for Missing Beat. No borrowed recordings.
class GameMusic {
  static final instance = GameMusic();
  AudioPlayer? _player;
  bool musicOn = true;
  bool sfxOn = true;
  bool _ready = false;
  String? _track;
  Uint8List? _groove;
  Uint8List? _rush;
  Timer? _duckTimer;

  AudioPlayer get _audio => _player ??= AudioPlayer();

  Future<void> prepare() async {
    if (_ready) return;
    try {
      await AudioPlayer.global.setAudioContext(AudioContext(
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
        android: AudioContextAndroid(
          isSpeakerphoneOn: true,
          stayAwake: false,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.game,
          audioFocus: AndroidAudioFocus.gain,
        ),
      ));
      await _audio.setReleaseMode(ReleaseMode.loop);
      await _audio.setVolume(0.28);
      final prefs = await LocalStore.read('mb-audio', {'music': true, 'sfx': true});
      musicOn = prefs['music'] != false;
      sfxOn = prefs['sfx'] != false;
      _ready = true;
    } catch (_) {}
  }

  Future<void> _save() => LocalStore.write('mb-audio', {'music': musicOn, 'sfx': sfxOn});

  Uint8List _loop({required bool rush}) {
    if (rush) {
      return _rush ??= LoFiMusic.wavBytes(rush: true);
    }
    return _groove ??= LoFiMusic.wavBytes(rush: false);
  }

  /// Starts or swaps the loop. Call from a tap so iOS will allow sound.
  Future<void> play({bool rush = false}) async {
    await prepare();
    if (!musicOn || !_ready) return;
    final next = rush ? 'lofi-rush' : 'lofi-groove';
    try {
      if (_track == next && _audio.state == PlayerState.playing) return;
      _track = next;
      await _audio.stop();
      await _audio.setReleaseMode(ReleaseMode.loop);
      await _audio.setVolume(0.28);
      await _audio.play(BytesSource(_loop(rush: rush), mimeType: 'audio/wav'));
    } catch (_) {}
  }

  Future<void> pause() async {
    try {
      await _player?.pause();
    } catch (_) {}
  }

  Future<void> resume() async {
    if (!musicOn || _track == null) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    try {
      await _player?.resume();
    } catch (_) {}
  }

  Future<void> duck() async {
    if (!musicOn || _player == null) return;
    try {
      await _player!.setVolume(0.12);
      _duckTimer?.cancel();
      _duckTimer = Timer(const Duration(milliseconds: 350), () {
        if (musicOn) _player?.setVolume(0.28);
      });
    } catch (_) {}
  }

  Future<void> toggleMusic({bool rush = false}) async {
    musicOn = !musicOn;
    await _save();
    if (musicOn) {
      await play(rush: rush);
    } else {
      await pause();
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
  }
}
