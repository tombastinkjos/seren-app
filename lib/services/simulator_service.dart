import 'dart:async';
import 'dart:math';

import '../models/sensor_sample.dart';
import 'sensor_source.dart';

/// Demo source for desktop/web or bench testing without hardware.
/// It produces slowly drifting, plausible physiological values and is always
/// labelled as a demo in the UI.
class SimulatedSensorSource implements SensorSource {
  SimulatedSensorSource({this.rateHz = 10});

  int rateHz;
  final _rng = Random();
  final _readings = StreamController<SensorReading>.broadcast();
  final _disconnected = StreamController<void>.broadcast();
  Timer? _timer;
  double _phase = 0;

  @override
  String get name => 'Demo simulator';

  @override
  Stream<SensorReading> get readings => _readings.stream;

  @override
  Stream<void> get disconnected => _disconnected.stream;

  @override
  Future<void> start() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final ms = (1000 / rateHz.clamp(1, 50)).round();
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) => _tick(ms));
  }

  void _tick(int ms) {
    _phase += ms / 1000.0;
    // Slow "stress episode" envelope, period ~90 s.
    final arousal = 0.5 + 0.5 * sin(_phase / 14.0);
    final gsr = 3.0 + 4.5 * arousal + _noise(0.08);
    final bpm = 66 + 24 * arousal + 2.5 * sin(_phase * 1.3) + _noise(0.6);
    final spo2 = 97.8 - 1.2 * arousal + _noise(0.12);
    if (!_readings.isClosed) {
      _readings.add(SensorReading(
        gsr: max(0.1, gsr),
        bpm: bpm,
        spo2: spo2.clamp(90.0, 100.0),
      ));
    }
  }

  double _noise(double amp) => (_rng.nextDouble() - 0.5) * 2 * amp;

  @override
  Future<void> setSampleRate(int hz) async {
    rateHz = hz;
    if (_timer != null) _schedule();
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _readings.close();
    await _disconnected.close();
  }
}
