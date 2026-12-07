import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants.dart';
import '../models/stress_result.dart';
import 'ble_controller.dart';
import 'config_controller.dart';
import 'providers.dart';
import 'signal_controller.dart';

class AnalysisState {
  const AnalysisState({
    this.latest,
    this.history = const [],
    this.busy = false,
    this.error,
  });

  final StressResult? latest;
  final List<StressResult> history; // newest first
  final bool busy;
  final String? error;

  AnalysisState copyWith({
    StressResult? latest,
    List<StressResult>? history,
    bool? busy,
    String? error,
    bool clearError = false,
  }) {
    return AnalysisState(
      latest: latest ?? this.latest,
      history: history ?? this.history,
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Runs the model on the most recent window of streamed data, manually or on
/// a timer, and keeps the persisted history.
class AnalysisController extends Notifier<AnalysisState> {
  Timer? _timer;

  @override
  AnalysisState build() {
    ref.onDispose(() => _timer?.cancel());

    ref.listen(bleControllerProvider.select((s) => s.status), (_, __) => _syncTimer());
    ref.listen(
      configProvider.select((c) => (c.autoAnalyze, c.windowSeconds)),
      (_, __) => _syncTimer(),
    );

    final history = ref.read(storageServiceProvider).loadHistory();
    Future.microtask(_syncTimer);
    return AnalysisState(
      history: history,
      latest: history.isEmpty ? null : history.first,
    );
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    final cfg = ref.read(configProvider);
    final connected = ref.read(bleControllerProvider).isConnected;
    if (cfg.autoAnalyze && connected) {
      _timer = Timer.periodic(
        Duration(seconds: cfg.windowSeconds),
        (_) => run(silent: true),
      );
    }
  }

  Future<void> run({bool silent = false}) async {
    if (state.busy) return;
    final cfg = ref.read(configProvider);
    final window = ref.read(signalProvider.notifier).recent(cfg.windowSeconds);

    state = state.copyWith(busy: true, clearError: true);
    try {
      final result = await ref
          .read(mlServiceProvider)
          .analyse(window: window, config: cfg);
      final history = [result, ...state.history]
          .take(AppLimits.maxHistoryEntries)
          .toList();
      state = state.copyWith(latest: result, history: history, busy: false);
      await ref.read(storageServiceProvider).saveHistory(history);
    } catch (e) {
      final msg = e is StateError ? e.message : 'Analysis failed: $e';
      // Timer-driven runs stay quiet when data is simply not ready yet.
      state = state.copyWith(busy: false, error: silent ? null : msg);
    }
  }

  Future<void> clearHistory() async {
    state = const AnalysisState();
    await ref.read(storageServiceProvider).saveHistory(const []);
  }
}

final analysisProvider =
    NotifierProvider<AnalysisController, AnalysisState>(AnalysisController.new);
