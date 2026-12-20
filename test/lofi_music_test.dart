import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/lofi_music.dart';
import 'package:missing_beat/music.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('relaxed loops stay in a laid-back tempo with no clipping', () {
    expect(LoFiMusic.grooveBpm, inInclusiveRange(70, 82));
    expect(LoFiMusic.rushBpm, inInclusiveRange(70, 82));
    expect(LoFiMusic.grooveBpm, lessThan(LoFiMusic.rushBpm));

    for (final rush in [false, true]) {
      final samples = LoFiMusic.render(rush: rush);
      expect(samples, isNotEmpty);
      var peak = 0.0;
      var maxJump = 0.0;
      for (var i = 0; i < samples.length; i++) {
        peak = peak < samples[i].abs() ? samples[i].abs() : peak;
        if (i > 0) {
          final jump = (samples[i] - samples[i - 1]).abs();
          if (jump > maxJump) maxJump = jump;
        }
      }
      expect(peak, lessThan(0.8));
      expect(peak, greaterThan(0.05));
      // Soft envelopes keep sample-to-sample motion well below a click.
      expect(maxJump, lessThan(0.08));
      final wav = LoFiMusic.wavBytes(rush: rush);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(wav.length, greaterThan(1000));
    }
  });

  test('music toggle flips the saved on/off state', () async {
    SharedPreferences.setMockInitialValues({});
    GameMusic.instance.resetForTests();
    expect(GameMusic.instance.musicOn, isTrue);
    await GameMusic.instance.toggleMusic();
    expect(GameMusic.instance.musicOn, isFalse);
    await GameMusic.instance.toggleMusic();
    expect(GameMusic.instance.musicOn, isTrue);
  });
}
