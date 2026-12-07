import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/app_config.dart';
import '../models/sensor_sample.dart';
import '../models/stress_result.dart';

/// Window features passed to a model. Keys look like `gsr_mean`, `hr_std`...
typedef FeatureMap = Map<String, double>;

class FeatureExtractor {
  FeatureExtractor._();

  /// Builds mean / std / min / max / slope(per second) for each enabled signal.
  /// Returns an empty map if there is not enough valid data.
  static FeatureMap extract(List<SensorSample> window, AppConfig cfg) {
    final out = <String, double>{};
    void add(String prefix, List<double> t, List<double> v) {
      if (v.length < 3) return;
      final n = v.length;
      final mean = v.reduce((a, b) => a + b) / n;
      final variance =
          v.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) / n;
      out['${prefix}_mean'] = mean;
      out['${prefix}_std'] = sqrt(variance);
      out['${prefix}_min'] = v.reduce(min);
      out['${prefix}_max'] = v.reduce(max);
      out['${prefix}_slope'] = _slope(t, v);
    }

    List<double> pick(double Function(SensorSample) f, List<double> ts) {
      final vs = <double>[];
      final tt = <double>[];
      for (final s in window) {
        final x = f(s);
        if (!x.isNaN) {
          vs.add(x);
          tt.add(s.t);
        }
      }
      ts.addAll(tt);
      return vs;
    }

    if (cfg.useGsr) {
      final t = <double>[];
      final v = pick((s) => s.gsr, t);
      add('gsr', t, v);
    }
    if (cfg.useHr) {
      final t = <double>[];
      final v = pick((s) => s.bpm, t);
      add('hr', t, v);
    }
    if (cfg.useSpo2) {
      final t = <double>[];
      final v = pick((s) => s.spo2, t);
      add('spo2', t, v);
    }
    return out;
  }

  static double _slope(List<double> t, List<double> v) {
    final n = t.length;
    final mt = t.reduce((a, b) => a + b) / n;
    final mv = v.reduce((a, b) => a + b) / n;
    var num = 0.0, den = 0.0;
    for (var i = 0; i < n; i++) {
      num += (t[i] - mt) * (v[i] - mv);
      den += (t[i] - mt) * (t[i] - mt);
    }
    return den == 0 ? 0 : num / den;
  }
}

/// Contract for any inference backend.
abstract class StressPredictor {
  String get sourceLabel;

  Future<Map<StressLevel, double>> predict({
    required MlModel model,
    required FeatureMap features,
  });
}

/// Calls the Python backend in backend/app.py.
///
/// POST {baseUrl}/predict
///   { "model": "random_forest", "features": { "gsr_mean": 5.1, ... } }
/// -> { "probabilities": { "low": 0.1, "moderate": 0.3, "high": 0.6 } }
class RemoteStressPredictor implements StressPredictor {
  RemoteStressPredictor(this.baseUrl, {http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  @override
  String get sourceLabel => 'Python backend';

  @override
  Future<Map<StressLevel, double>> predict({
    required MlModel model,
    required FeatureMap features,
  }) async {
    final uri = Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}/predict');
    final res = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'model': model.apiName, 'features': features}),
        )
        .timeout(const Duration(seconds: 10));

    if (res.statusCode != 200) {
      throw Exception('Backend returned ${res.statusCode}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final p = (body['probabilities'] as Map).cast<String, dynamic>();
    final probs = {
      for (final l in StressLevel.values)
        l: (p[l.name] as num?)?.toDouble() ?? 0.0,
    };
    return _normalise(probs);
  }
}

/// Transparent rule-based placeholder used when no backend is configured.
/// It is NOT a trained model: it exists so the app runs end to end before
/// your XGBoost / RF / SVM models are deployed. Replace it via a backend or
/// the TFLite template in tflite_predictor.dart.
class RuleBasedPredictor implements StressPredictor {
  @override
  String get sourceLabel => 'On-device rule-based fallback';

  @override
  Future<Map<StressLevel, double>> predict({
    required MlModel model,
    required FeatureMap features,
  }) async {
    double score = 0;
    double weight = 0;

    void contribute(double? x, double lo, double hi, double w) {
      if (x == null) return;
      score += ((x - lo) / (hi - lo)).clamp(0.0, 1.0) * w;
      weight += w;
    }

    // Typical ranges for resting vs. aroused wrist signals.
    contribute(features['gsr_mean'], 2.0, 10.0, 0.35);
    contribute(features['gsr_slope'], 0.0, 0.15, 0.15);
    contribute(features['hr_mean'], 62.0, 105.0, 0.30);
    contribute(features['hr_std'], 1.0, 8.0, 0.10);
    // Lower SpO2 mean nudges the score up slightly.
    final spo2 = features['spo2_mean'];
    contribute(spo2 == null ? null : 100 - spo2, 1.0, 6.0, 0.10);

    if (weight == 0) {
      return {
        StressLevel.low: 1 / 3,
        StressLevel.moderate: 1 / 3,
        StressLevel.high: 1 / 3,
      };
    }
    final s = score / weight; // 0..1

    double bump(double centre, double width) =>
        exp(-pow((s - centre) / width, 2).toDouble());
    return _normalise({
      StressLevel.low: bump(0.1, 0.25),
      StressLevel.moderate: bump(0.5, 0.2),
      StressLevel.high: bump(0.9, 0.25),
    });
  }
}

Map<StressLevel, double> _normalise(Map<StressLevel, double> p) {
  final total = p.values.fold<double>(0, (a, b) => a + b);
  if (total <= 0) {
    return {for (final l in StressLevel.values) l: 1 / 3};
  }
  return {for (final e in p.entries) e.key: e.value / total};
}

/// Facade used by the analysis controller.
class MlService {
  MlService({StressPredictor? fallback})
      : _fallback = fallback ?? RuleBasedPredictor();

  final StressPredictor _fallback;

  Future<StressResult> analyse({
    required List<SensorSample> window,
    required AppConfig config,
  }) async {
    if (!config.hasAnySignal) {
      throw StateError('Select at least one signal in Configuration.');
    }
    final features = FeatureExtractor.extract(window, config);
    if (features.isEmpty) {
      throw StateError(
        'Not enough valid data in the last ${config.windowSeconds}s.',
      );
    }

    final StressPredictor predictor = config.backendUrl.trim().isNotEmpty
        ? RemoteStressPredictor(config.backendUrl.trim())
        : _fallback;

    final probs = await predictor.predict(model: config.model, features: features);
    final level = probs.entries.reduce((a, b) => a.value >= b.value ? a : b).key;

    return StressResult(
      level: level,
      probabilities: probs,
      timestamp: DateTime.now(),
      modelLabel: config.model.label,
      source: predictor.sourceLabel,
      windowSeconds: config.windowSeconds,
    );
  }
}
