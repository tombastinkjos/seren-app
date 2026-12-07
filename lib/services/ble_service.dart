import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../core/constants.dart';
import '../models/sensor_sample.dart';
import 'sensor_source.dart';

/// Packet decoding, kept separate so it can be unit-tested.
class SerenPacketParser {
  SerenPacketParser._();

  static SensorReading? parse(List<int> bytes) {
    if (bytes.isEmpty) return null;

    // CSV text fallback: "gsr,bpm,spo2"
    if (bytes.contains(0x2C)) {
      try {
        final parts = utf8.decode(bytes).trim().split(',');
        if (parts.length < 3) return null;
        final gsr = double.parse(parts[0]);
        final bpm = double.parse(parts[1]);
        final spo2 = double.parse(parts[2]);
        return SensorReading(
          gsr: gsr,
          bpm: bpm > 0 ? bpm : double.nan,
          spo2: spo2 > 0 ? spo2 : double.nan,
        );
      } catch (_) {
        return null;
      }
    }

    // Binary: 3 x uint16 little-endian.
    if (bytes.length < 6) return null;
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    final gsr = data.getUint16(0, Endian.little) / 100.0;
    final bpmRaw = data.getUint16(2, Endian.little);
    final spo2Raw = data.getUint16(4, Endian.little);
    return SensorReading(
      gsr: gsr,
      bpm: bpmRaw == 0 ? double.nan : bpmRaw / 10.0,
      spo2: spo2Raw == 0 ? double.nan : spo2Raw / 10.0,
    );
  }
}

class BleScanner {
  Stream<List<ScanResult>> get results => FlutterBluePlus.scanResults;

  Stream<bool> get isScanning => FlutterBluePlus.isScanning;

  Future<void> start({Duration timeout = const Duration(seconds: 8)}) async {
    await FlutterBluePlus.startScan(
      timeout: timeout,
      // Web Bluetooth only grants access to services declared up front;
      // without this, discoverServices() fails with a SecurityError.
      // Ignored on Android / iOS / desktop.
      webOptionalServices: [Guid(BleUuids.service)],
    );
  }

  Future<void> stop() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  static bool isSeren(ScanResult r) {
    final name = r.advertisementData.advName.isNotEmpty
        ? r.advertisementData.advName
        : r.device.platformName;
    return name.toUpperCase().startsWith(BleUuids.deviceNamePrefix) ||
        r.advertisementData.serviceUuids
            .contains(Guid(BleUuids.service));
  }

  static String nameOf(ScanResult r) {
    final n = r.advertisementData.advName.isNotEmpty
        ? r.advertisementData.advName
        : r.device.platformName;
    return n;
  }
}

/// Real device connection over BLE.
class BleSensorSource implements SensorSource {
  BleSensorSource(this.device);

  final BluetoothDevice device;

  final _readings = StreamController<SensorReading>.broadcast();
  final _disconnected = StreamController<void>.broadcast();

  StreamSubscription<List<int>>? _valueSub;
  StreamSubscription<BluetoothConnectionState>? _stateSub;
  BluetoothCharacteristic? _configChar;
  bool _stopping = false;

  @override
  String get name =>
      device.platformName.isNotEmpty ? device.platformName : device.remoteId.str;

  @override
  Stream<SensorReading> get readings => _readings.stream;

  @override
  Stream<void> get disconnected => _disconnected.stream;

  @override
  Future<void> start() async {
    _stopping = false;
    await device.connect(timeout: const Duration(seconds: 15));

    // Give connection a moment to stabilize before GATT requests
    await Future.delayed(const Duration(milliseconds: 400));

    // MTU is only supported on Android; Web and iOS negotiate automatically.
    if (!kIsWeb) {
      try {
        await device.requestMtu(64);
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 200));
    }

    final services = await device.discoverServices(subscribeToServicesChanged: false);
    final service = services.firstWhere(
      (s) => s.uuid == Guid(BleUuids.service),
      orElse: () =>
          throw StateError('SEREN service not found on this device.'),
    );

    final dataChar = service.characteristics.firstWhere(
      (c) => c.uuid == Guid(BleUuids.data),
      orElse: () =>
          throw StateError('SEREN data characteristic not found.'),
    );

    for (final c in service.characteristics) {
      if (c.uuid == Guid(BleUuids.config)) _configChar = c;
    }

    _valueSub = dataChar.onValueReceived.listen((bytes) {
      final r = SerenPacketParser.parse(bytes);
      if (r != null && !_readings.isClosed) _readings.add(r);
    });
    device.cancelWhenDisconnected(_valueSub!);

    // Short pause to ensure GATT table and descriptors are ready
    await Future.delayed(const Duration(milliseconds: 300));

    if (!dataChar.isNotifying) {
      try {
        await dataChar.setNotifyValue(true).timeout(
          const Duration(seconds: 5),
          onTimeout: () => true,
        );
      } catch (e) {
        // Retry once after a brief delay if needed
        try {
          await Future.delayed(const Duration(milliseconds: 500));
          await dataChar.setNotifyValue(true).timeout(
            const Duration(seconds: 5),
            onTimeout: () => true,
          );
        } catch (_) {}
      }
    }

    _stateSub = device.connectionState.listen((s) {
      if (s == BluetoothConnectionState.disconnected && !_stopping) {
        if (!_disconnected.isClosed) _disconnected.add(null);
      }
    });
  }

  @override
  Future<void> setSampleRate(int hz) async {
    final c = _configChar;
    if (c == null) return;
    try {
      await c.write([hz.clamp(1, 100)], withoutResponse: false);
    } catch (_) {
      // Device may not support runtime config; ignore.
    }
  }

  @override
  Future<void> stop() async {
    _stopping = true;
    await _valueSub?.cancel();
    await _stateSub?.cancel();
    _valueSub = null;
    _stateSub = null;
    try {
      await device.disconnect();
    } catch (_) {}
    await _readings.close();
    await _disconnected.close();
  }
}
