/// One decoded packet from the device. [bpm] and [spo2] are NaN when the
/// device reports no valid reading (e.g. no finger on the MAX30102).
class SensorReading {
  const SensorReading({
    required this.gsr,
    required this.bpm,
    required this.spo2,
  });

  /// Skin conductance in microsiemens.
  final double gsr;
  final double bpm;
  final double spo2;
}

/// A reading stamped with seconds since the session started.
class SensorSample {
  const SensorSample({
    required this.t,
    required this.gsr,
    required this.bpm,
    required this.spo2,
  });

  final double t;
  final double gsr;
  final double bpm;
  final double spo2;
}

enum SignalKind { gsr, hr, spo2 }

extension SignalKindX on SignalKind {
  String get label => switch (this) {
        SignalKind.gsr => 'EDA / GSR',
        SignalKind.hr => 'Heart Rate',
        SignalKind.spo2 => 'SpO₂',
      };

  String get unit => switch (this) {
        SignalKind.gsr => 'µS',
        SignalKind.hr => 'BPM',
        SignalKind.spo2 => '%',
      };

  int get decimals => switch (this) {
        SignalKind.gsr => 2,
        SignalKind.hr => 0,
        SignalKind.spo2 => 1,
      };
}
