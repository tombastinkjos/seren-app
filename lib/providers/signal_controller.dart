import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants.dart';
import '../models/sensor_sample.dart';
import 'ble_controller.dart';
import 'config_controller.dart';

/// Immutable snapshot of one signal for the UI.
class SignalSeries {
  const SignalSeries({
    this.times = const [],
    this.values = const [],
    this.mean,
    this.latest,
  });

  final List<double> times;
  final List<double> values; // NaN = no valid reading
  final double? mean; // running mean since connection
  final double? latest;

  bool get isEmpty => times.isEmpty;
}

class SignalState {
  const SignalState({
    this.gsr = const SignalSeries(),
    this.hr = const SignalSeries(),
    this.spo2 = const SignalSeries(),
    this.sampleCount = 0,
    this.elapsed = 0,
  });

  final SignalSeries gsr;
  final SignalSeries hr;
  final SignalSeries spo2;
  final int sampleCount;
  final double elapsed;

  SignalSeries of(SignalKind k) => switch (k) {
        SignalKind.gsr => gsr,
        SignalKind.hr => hr,
        SignalKind.spo2 => spo2,
      };
}

/// Fixed-size ring buffer with a running mean over the *whole* session
/// (so the average is not biased by the visible window).
class _Ring {
  final Queue<double> t = Queue();
  final Queue<double> v = Queue();
  double _sum = 0;
  int _validCount = 0;
  double? latest;

  void add(double time, double value) {
    t.addLast(time);
    v.addLast(value);
    if (!value.isNaN) {
      _sum += value;
      _validCount++;
      latest = value;
    }
    while (t.length > AppLimits.maxChartPoints) {
      t.removeFirst();
      v.removeFirst();
    }
  }

  SignalSeries snapshot() => SignalSeries(
        times: List<double>.of(t),
        values: List<double>.of(v),
        mean: _validCount == 0 ? null : _sum / _validCount,
        latest: latest,
      );
}

/// Buffers readings and publishes a snapshot at ~10 Hz so the charts stay
/// smooth regardless of the sampling rate. Plotting only happens while the
/// link is connected.
class SignalController extends Notifier<SignalState> {
  _Ring _g = _Ring();
  _Ring _h = _Ring();
  _Ring _s = _Ring();
  final List<SensorSample> _log = [];

  StreamSubscription<SensorReading>? _sub;
  Timer? _ticker;
  Stopwatch? _clock;
  double _lastAccepted = -1;
  int _count = 0;
  bool _dirty = false;

  @override
  SignalState build() {
    ref.onDispose(_dispose);

    _sub = ref.read(bleControllerProvider.notifier).readings.listen(_onReading);

    ref.listen(bleControllerProvider.select((s) => s.status), (prev, next) {
      if (next == BleStatus.connected) {
        _begin();
      } else if (prev == BleStatus.connected) {
        _end();
      }
    });

    return const SignalState();
  }

  void _begin() {
    _reset();
    _clock = Stopwatch()..start();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (_dirty) _publish();
    });
  }

  void _end() {
    _ticker?.cancel();
    _ticker = null;
    _clock?.stop();
    if (_dirty) _publish();
  }

  void _reset() {
    // Fresh rings so running means restart for each session.
    _g = _Ring();
    _h = _Ring();
    _s = _Ring();
    _ticker?.cancel();
    _log.clear();
    _lastAccepted = -1;
    _count = 0;
    _dirty = false;
    state = const SignalState();
  }

  void _onReading(SensorReading r) {
    final clock = _clock;
    if (ref.read(bleControllerProvider).status != BleStatus.connected ||
        clock == null) {
      return;
    }
    final t = clock.elapsedMilliseconds / 1000.0;

    // Honour the configured sampling rate even if the device sends faster.
    final hz = ref.read(configProvider).sampleRateHz;
    if (_lastAccepted >= 0 && (t - _lastAccepted) < (1.0 / hz) * 0.9) return;
    _lastAccepted = t;

    _g.add(t, r.gsr);
    _h.add(t, r.bpm);
    _s.add(t, r.spo2);
    _count++;

    _log.add(SensorSample(t: t, gsr: r.gsr, bpm: r.bpm, spo2: r.spo2));
    if (_log.length > AppLimits.maxLogSamples) {
      _log.removeRange(0, _log.length - AppLimits.maxLogSamples);
    }
    _dirty = true;
  }

  void _publish() {
    _dirty = false;
    state = SignalState(
      gsr: _g.snapshot(),
      hr: _h.snapshot(),
      spo2: _s.snapshot(),
      sampleCount: _count,
      elapsed: _clock?.elapsedMilliseconds == null
          ? 0
          : _clock!.elapsedMilliseconds / 1000.0,
    );
  }

  /// Samples from the last [seconds] of the current session.
  List<SensorSample> recent(int seconds) {
    if (_log.isEmpty) return const [];
    final cutoff = _log.last.t - seconds;
    final start = _log.indexWhere((s) => s.t >= cutoff);
    return start < 0 ? const [] : _log.sublist(start);
  }

  void _dispose() {
    _sub?.cancel();
    _ticker?.cancel();
  }
}

final signalProvider =
    NotifierProvider<SignalController, SignalState>(SignalController.new);
