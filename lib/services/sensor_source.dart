import '../models/sensor_sample.dart';

/// Anything that produces [SensorReading]s: the real BLE link or the demo
/// simulator. The controllers only depend on this interface.
abstract class SensorSource {
  String get name;

  /// Emits decoded readings once [start] has completed.
  Stream<SensorReading> get readings;

  /// Completes when the source is live. Throws on failure.
  Future<void> start();

  /// Completes the stream of connection-loss events; fires once if the link drops.
  Stream<void> get disconnected;

  /// Best-effort: ask the device to change its sampling rate.
  Future<void> setSampleRate(int hz);

  Future<void> stop();
}
