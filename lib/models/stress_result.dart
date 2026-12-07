import 'dart:ui';

import '../core/theme.dart';

enum StressLevel { low, moderate, high }

extension StressLevelX on StressLevel {
  String get label => switch (this) {
        StressLevel.low => 'Low',
        StressLevel.moderate => 'Moderate',
        StressLevel.high => 'High',
      };

  Color get color => switch (this) {
        StressLevel.low => StressColors.low,
        StressLevel.moderate => StressColors.moderate,
        StressLevel.high => StressColors.high,
      };

  String get advice => switch (this) {
        StressLevel.low =>
          'Physiological markers are within a relaxed range.',
        StressLevel.moderate =>
          'Some arousal detected. Consider slow breathing or a short break.',
        StressLevel.high =>
          'Strong arousal markers. Pause, breathe slowly and reassess.',
      };
}

class StressResult {
  const StressResult({
    required this.level,
    required this.probabilities,
    required this.timestamp,
    required this.modelLabel,
    required this.source,
    required this.windowSeconds,
  });

  final StressLevel level;

  /// Keyed by [StressLevel]; values sum to ~1.
  final Map<StressLevel, double> probabilities;
  final DateTime timestamp;
  final String modelLabel;

  /// "Backend" or "On-device fallback".
  final String source;
  final int windowSeconds;

  /// 0-100 composite used for the trend chart.
  double get score =>
      (probabilities[StressLevel.moderate] ?? 0) * 50 +
      (probabilities[StressLevel.high] ?? 0) * 100;

  double get confidence => probabilities[level] ?? 0;

  Map<String, dynamic> toJson() => {
        'level': level.name,
        'p': {for (final e in probabilities.entries) e.key.name: e.value},
        'ts': timestamp.toIso8601String(),
        'model': modelLabel,
        'source': source,
        'window': windowSeconds,
      };

  factory StressResult.fromJson(Map<String, dynamic> j) {
    final p = (j['p'] as Map).cast<String, dynamic>();
    return StressResult(
      level: StressLevel.values.firstWhere((l) => l.name == j['level']),
      probabilities: {
        for (final l in StressLevel.values)
          l: (p[l.name] as num?)?.toDouble() ?? 0,
      },
      timestamp: DateTime.parse(j['ts'] as String),
      modelLabel: j['model'] as String? ?? '',
      source: j['source'] as String? ?? '',
      windowSeconds: (j['window'] as num?)?.toInt() ?? 0,
    );
  }
}
