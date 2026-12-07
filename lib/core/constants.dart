/// BLE contract shared with the ESP32-S3 firmware (see firmware/seren_ble.ino).
class BleUuids {
  BleUuids._();

  static const String service = '5e7e0001-6f5a-4b8e-9c1d-2a3b4c5d6e7f';

  /// Notify characteristic. 6-byte little-endian packet:
  ///   uint16 gsr   (microsiemens x 100)
  ///   uint16 bpm   (BPM x 10, 0 = no valid reading)
  ///   uint16 spo2  (percent x 10, 0 = no valid reading)
  /// A CSV text payload "gsr,bpm,spo2" (plain units) is also accepted.
  static const String data = '5e7e0002-6f5a-4b8e-9c1d-2a3b4c5d6e7f';

  /// Optional write characteristic. 1 byte: sampling rate in Hz.
  static const String config = '5e7e0003-6f5a-4b8e-9c1d-2a3b4c5d6e7f';

  static const String deviceNamePrefix = 'SEREN';
}

class AppLimits {
  AppLimits._();

  /// Points kept per chart (ring buffer size).
  static const int maxChartPoints = 300;

  /// Hard cap on the analysis log so memory stays bounded.
  static const int maxLogSamples = 30000;

  static const int maxHistoryEntries = 200;
}

class StorageKeys {
  StorageKeys._();

  static const String config = 'seren.config';
  static const String history = 'seren.history';
  static const String themeMode = 'seren.themeMode';
  static const String profileName = 'seren.profile.name';
  static const String profileAge = 'seren.profile.age';
}
