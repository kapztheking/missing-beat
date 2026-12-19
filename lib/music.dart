import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'local_store.dart';

/// Original looping grooves written for Missing Beat. No borrowed recordings.
class GameMusic {
  static final instance = GameMusic();
  final AudioPlayer _player = AudioPlayer();
  bool musicOn = true;
  bool sfxOn = true;
  bool _ready = false;
  String? _track;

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
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(0.32);
      final prefs = await LocalStore.read('mb-audio', {'music': true, 'sfx': true});
      musicOn = prefs['music'] != false;
      sfxOn = prefs['sfx'] != false;
      _ready = true;
    } catch (_) {}
  }

  Future<void> _save() => LocalStore.write('mb-audio', {'music': musicOn, 'sfx': sfxOn});

  /// Starts or swaps the loop. Call from a tap so iOS will allow sound.
  Future<void> play({bool rush = false}) async {
    await prepare();
    if (!musicOn || !_ready) return;
    final next = rush ? 'music/rush.wav' : 'music/groove.wav';
    try {
      if (_track == next && _player.state == PlayerState.playing) return;
      _track = next;
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(0.32);
      await _player.play(AssetSource(next));
    } catch (_) {}
  }

  Future<void> pause() async {
    try { await _player.pause(); } catch (_) {}
  }

  Future<void> resume() async {
    if (!musicOn || _track == null) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    try { await _player.resume(); } catch (_) {}
  }

  Future<void> duck() async {
    if (!musicOn) return;
    try {
      await _player.setVolume(0.12);
      Future.delayed(const Duration(milliseconds: 350), () {
        if (musicOn) _player.setVolume(0.32);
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
}
