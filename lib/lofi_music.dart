import 'dart:math';
import 'dart:typed_data';

/// Warm, unhurried lo-fi loops written for Missing Beat. No percussion ticks.
class LoFiMusic {
  static const sampleRate = 22050;
  static const grooveBpm = 76.0;
  static const rushBpm = 82.0;
  static const bars = 4;
  static const beatsPerBar = 4;

  static double bpm({required bool rush}) => rush ? rushBpm : grooveBpm;

  static double durationSeconds({required bool rush}) =>
      bars * beatsPerBar * 60 / bpm(rush: rush);

  static Float64List render({required bool rush}) {
    final tempo = bpm(rush: rush);
    final beat = 60 / tempo;
    final totalBeats = bars * beatsPerBar;
    final frames = (durationSeconds(rush: rush) * sampleRate).round();
    final out = Float64List(frames);
    const chords = [
      [130.81, 164.81, 196.00, 246.94], // Cmaj7
      [110.00, 130.81, 164.81, 196.00], // Am7
      [87.31, 110.00, 130.81, 164.81], // Fmaj7
      [98.00, 123.47, 146.83, 164.81], // G6
    ];

    for (var bar = 0; bar < bars; bar++) {
      final chord = chords[bar % chords.length];
      final start = bar * beatsPerBar * beat;
      final length = beatsPerBar * beat;
      _voice(out, start, length, chord[0] / 2, 0.16, sine: true);
      for (var i = 0; i < chord.length; i++) {
        _voice(out, start + 0.02 * i, length - 0.04, chord[i], 0.055,
            sine: i.isEven);
      }
    }

    // Soft loop edges so the restart never clicks.
    final fade = (0.04 * sampleRate).round();
    for (var i = 0; i < fade && i < frames; i++) {
      final gain = i / fade;
      out[i] *= gain;
      out[frames - 1 - i] *= gain;
    }

    var peak = 0.0;
    for (final sample in out) {
      peak = max(peak, sample.abs());
    }
    if (peak > 0.72) {
      final scale = 0.72 / peak;
      for (var i = 0; i < out.length; i++) {
        out[i] *= scale;
      }
    }
    // totalBeats is used to keep the loop aligned to whole bars.
    assert(totalBeats == 16);
    return out;
  }

  static void _voice(
    Float64List out,
    double startSec,
    double lengthSec,
    double freq,
    double amp, {
    required bool sine,
  }) {
    final start = (startSec * sampleRate).round().clamp(0, out.length);
    final end = ((startSec + lengthSec) * sampleRate).round().clamp(0, out.length);
    final attack = 0.22 * sampleRate;
    final release = 0.48 * sampleRate;
    final span = max(1, end - start);
    for (var i = start; i < end; i++) {
      final t = (i - start) / sampleRate;
      final pos = i - start;
      var env = 1.0;
      if (pos < attack) {
        env = pos / attack;
      }
      final remain = span - pos;
      if (remain < release) {
        env *= remain / release;
      }
      env = env * env * (3 - 2 * env); // smoothstep
      final phase = 2 * pi * freq * t;
      final tone = sine ? sin(phase) : _softTriangle(phase);
      out[i] += tone * amp * env;
    }
  }

  static double _softTriangle(double phase) {
    final wrapped = (phase / (2 * pi)) % 1.0;
    final tri = wrapped < 0.5 ? (wrapped * 4 - 1) : (3 - wrapped * 4);
    return tri * 0.72 + sin(phase) * 0.28;
  }

  static Uint8List wavBytes({required bool rush}) {
    final samples = render(rush: rush);
    final dataSize = samples.length * 2;
    final bytes = BytesBuilder();
    void ascii(String value) => bytes.add(value.codeUnits);
    void u32(int value) {
      bytes.add([
        value & 0xff,
        (value >> 8) & 0xff,
        (value >> 16) & 0xff,
        (value >> 24) & 0xff,
      ]);
    }

    void u16(int value) {
      bytes.add([value & 0xff, (value >> 8) & 0xff]);
    }

    ascii('RIFF');
    u32(36 + dataSize);
    ascii('WAVE');
    ascii('fmt ');
    u32(16);
    u16(1);
    u16(1);
    u32(sampleRate);
    u32(sampleRate * 2);
    u16(2);
    u16(16);
    ascii('data');
    u32(dataSize);
    for (final sample in samples) {
      final clipped = sample.clamp(-0.95, 0.95);
      final pcm = (clipped * 32767).round().clamp(-32767, 32767);
      u16(pcm < 0 ? pcm + 65536 : pcm);
    }
    return bytes.toBytes();
  }
}
