import 'package:sonora_audio_engine/sonora_audio_engine.dart';

/// IO wrapper around the native C++ [SonoraAudioEngine] FFI handle.
class NativeEqBridge {
  NativeEqBridge._(this._engine);

  final SonoraAudioEngine _engine;

  static NativeEqBridge? tryCreate({int sampleRate = 48000, int channels = 2}) {
    try {
      final engine = SonoraAudioEngine.create(
        sampleRate: sampleRate,
        channels: channels,
      );
      engine.initStandardEq(numBands: 10);
      engine.isEqEnabled = true;
      engine.isLimiterEnabled = true;
      return NativeEqBridge._(engine);
    } catch (_) {
      return null;
    }
  }

  set isEqEnabled(bool value) => _engine.isEqEnabled = value;
  set isLimiterEnabled(bool value) => _engine.isLimiterEnabled = value;
  set preampGain(double gainDb) => _engine.preampGain = gainDb;

  void initStandardEq({required int numBands}) =>
      _engine.initStandardEq(numBands: numBands);

  void setEqBandGain(int index, double gainDb) =>
      _engine.setEqBandGain(index, gainDb);

  void dispose() => _engine.dispose();
}
