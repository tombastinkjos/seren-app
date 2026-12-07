import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_config.dart';
import 'providers.dart';

class ConfigController extends Notifier<AppConfig> {
  @override
  AppConfig build() => ref.read(storageServiceProvider).loadConfig();

  void update(AppConfig Function(AppConfig c) change) {
    state = change(state);
    ref.read(storageServiceProvider).saveConfig(state);
  }

  void toggleSignal({bool? gsr, bool? hr, bool? spo2}) => update(
        (c) => c.copyWith(useGsr: gsr, useHr: hr, useSpo2: spo2),
      );

  void setModel(MlModel m) => update((c) => c.copyWith(model: m));
  void setWindow(int s) => update((c) => c.copyWith(windowSeconds: s));
  void setSampleRate(int hz) => update((c) => c.copyWith(sampleRateHz: hz));
  void setAutoAnalyze(bool v) => update((c) => c.copyWith(autoAnalyze: v));
  void setBackendUrl(String u) => update((c) => c.copyWith(backendUrl: u));
  void reset() => update((_) => const AppConfig());
}

final configProvider =
    NotifierProvider<ConfigController, AppConfig>(ConfigController.new);
