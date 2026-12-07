import 'dart:convert';

enum MlModel { xgboost, randomForest, svm }

extension MlModelX on MlModel {
  String get label => switch (this) {
        MlModel.xgboost => 'XGBoost',
        MlModel.randomForest => 'Random Forest',
        MlModel.svm => 'SVM',
      };

  /// Identifier sent to the Python backend.
  String get apiName => switch (this) {
        MlModel.xgboost => 'xgboost',
        MlModel.randomForest => 'random_forest',
        MlModel.svm => 'svm',
      };
}

class AppConfig {
  const AppConfig({
    this.useGsr = true,
    this.useHr = true,
    this.useSpo2 = true,
    this.model = MlModel.randomForest,
    this.windowSeconds = 30,
    this.sampleRateHz = 10,
    this.autoAnalyze = true,
    this.backendUrl = '',
  });

  final bool useGsr;
  final bool useHr;
  final bool useSpo2;
  final MlModel model;

  /// Length of the sliding window passed to the model, in seconds.
  final int windowSeconds;

  /// Requested sampling rate in Hz (sent to the device, also caps the charts).
  final int sampleRateHz;

  /// Re-run the analysis automatically every [windowSeconds].
  final bool autoAnalyze;

  /// Base URL of the Python inference backend. Empty = on-device fallback.
  final String backendUrl;

  bool get hasAnySignal => useGsr || useHr || useSpo2;

  AppConfig copyWith({
    bool? useGsr,
    bool? useHr,
    bool? useSpo2,
    MlModel? model,
    int? windowSeconds,
    int? sampleRateHz,
    bool? autoAnalyze,
    String? backendUrl,
  }) {
    return AppConfig(
      useGsr: useGsr ?? this.useGsr,
      useHr: useHr ?? this.useHr,
      useSpo2: useSpo2 ?? this.useSpo2,
      model: model ?? this.model,
      windowSeconds: windowSeconds ?? this.windowSeconds,
      sampleRateHz: sampleRateHz ?? this.sampleRateHz,
      autoAnalyze: autoAnalyze ?? this.autoAnalyze,
      backendUrl: backendUrl ?? this.backendUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'useGsr': useGsr,
        'useHr': useHr,
        'useSpo2': useSpo2,
        'model': model.name,
        'windowSeconds': windowSeconds,
        'sampleRateHz': sampleRateHz,
        'autoAnalyze': autoAnalyze,
        'backendUrl': backendUrl,
      };

  factory AppConfig.fromJson(Map<String, dynamic> j) {
    const d = AppConfig();
    return AppConfig(
      useGsr: j['useGsr'] as bool? ?? d.useGsr,
      useHr: j['useHr'] as bool? ?? d.useHr,
      useSpo2: j['useSpo2'] as bool? ?? d.useSpo2,
      model: MlModel.values.firstWhere(
        (m) => m.name == j['model'],
        orElse: () => d.model,
      ),
      windowSeconds: (j['windowSeconds'] as num?)?.toInt() ?? d.windowSeconds,
      sampleRateHz: (j['sampleRateHz'] as num?)?.toInt() ?? d.sampleRateHz,
      autoAnalyze: j['autoAnalyze'] as bool? ?? d.autoAnalyze,
      backendUrl: j['backendUrl'] as String? ?? d.backendUrl,
    );
  }

  String encode() => jsonEncode(toJson());

  static AppConfig decode(String? s) {
    if (s == null) return const AppConfig();
    try {
      return AppConfig.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return const AppConfig();
    }
  }
}
