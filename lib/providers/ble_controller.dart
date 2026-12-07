import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/sensor_sample.dart';
import '../services/ble_service.dart';
import '../services/sensor_source.dart';
import '../services/simulator_service.dart';
import 'config_controller.dart';
import 'providers.dart';

enum BleStatus { disconnected, scanning, connecting, connected, error }

class BleState {
  const BleState({
    this.status = BleStatus.disconnected,
    this.deviceName,
    this.isDemo = false,
    this.error,
    this.scanResults = const [],
  });

  final BleStatus status;
  final String? deviceName;
  final bool isDemo;
  final String? error;
  final List<ScanResult> scanResults;

  bool get isConnected => status == BleStatus.connected;

  BleState copyWith({
    BleStatus? status,
    String? deviceName,
    bool? isDemo,
    String? error,
    bool clearError = false,
    bool clearDevice = false,
    List<ScanResult>? scanResults,
  }) {
    return BleState(
      status: status ?? this.status,
      deviceName: clearDevice ? null : (deviceName ?? this.deviceName),
      isDemo: isDemo ?? this.isDemo,
      error: clearError ? null : (error ?? this.error),
      scanResults: scanResults ?? this.scanResults,
    );
  }
}

/// Owns the sensor link (BLE or demo). Everything downstream consumes the
/// [readings] stream and only receives data while status == connected.
class BleController extends Notifier<BleState> {
  final _readings = StreamController<SensorReading>.broadcast();
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<bool>? _scanningSub;
  StreamSubscription<SensorReading>? _readSub;
  StreamSubscription<void>? _dropSub;
  SensorSource? _source;

  Stream<SensorReading> get readings => _readings.stream;

  @override
  BleState build() {
    ref.onDispose(() {
      _scanSub?.cancel();
      _scanningSub?.cancel();
      _readSub?.cancel();
      _dropSub?.cancel();
      _source?.stop();
      _readings.close();
    });

    // Push sampling-rate changes to the device while connected.
    ref.listen(configProvider.select((c) => c.sampleRateHz), (_, hz) {
      _source?.setSampleRate(hz);
    });

    return const BleState();
  }

  BleScanner get _scanner => ref.read(bleScannerProvider);

  Future<bool> _ensurePermissions() async {
    if (kIsWeb) return true;
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();
    }
    return true;
  }

  Future<void> startScan() async {
    if (state.status == BleStatus.connecting ||
        state.status == BleStatus.connected) {
      return;
    }
    state = state.copyWith(
      status: BleStatus.scanning,
      scanResults: const [],
      clearError: true,
    );

    try {
      if (!await FlutterBluePlus.isSupported) {
        state = state.copyWith(
          status: BleStatus.error,
          error: 'Bluetooth LE is not supported on this platform. '
              'Use the demo simulator to explore the app.',
        );
        return;
      }
      await _ensurePermissions();

      final adapter = await FlutterBluePlus.adapterState.first;
      if (adapter != BluetoothAdapterState.on) {
        state = state.copyWith(
          status: BleStatus.error,
          error: 'Bluetooth is turned off. Enable it and scan again.',
        );
        return;
      }

      await _scanSub?.cancel();
      await _scanningSub?.cancel();

      _scanSub = _scanner.results.listen((results) {
        final named = results.where((r) => BleScanner.nameOf(r).isNotEmpty).toList()
          ..sort((a, b) {
            final sa = BleScanner.isSeren(a) ? 0 : 1;
            final sb = BleScanner.isSeren(b) ? 0 : 1;
            if (sa != sb) return sa - sb;
            return b.rssi.compareTo(a.rssi);
          });
        state = state.copyWith(scanResults: named);
      });

      _scanningSub = _scanner.isScanning.listen((scanning) {
        if (!scanning && state.status == BleStatus.scanning) {
          state = state.copyWith(status: BleStatus.disconnected);
        }
      });

      await _scanner.start();
    } catch (e) {
      state = state.copyWith(status: BleStatus.error, error: 'Scan failed: $e');
    }
  }

  Future<void> stopScan() async {
    await _scanner.stop();
    if (state.status == BleStatus.scanning) {
      state = state.copyWith(status: BleStatus.disconnected);
    }
  }

  Future<void> connect(ScanResult result) async {
    await _scanner.stop();
    await _attach(
      BleSensorSource(result.device),
      isDemo: false,
    );
  }

  Future<void> connectDemo() async {
    await _scanner.stop();
    final rate = ref.read(configProvider).sampleRateHz;
    await _attach(SimulatedSensorSource(rateHz: rate), isDemo: true);
  }

  Future<void> _attach(SensorSource source, {required bool isDemo}) async {
    await _teardownSource();
    _source = source;
    state = state.copyWith(
      status: BleStatus.connecting,
      deviceName: source.name,
      isDemo: isDemo,
      clearError: true,
    );

    try {
      await source.start();
      _readSub = source.readings.listen((r) {
        if (!_readings.isClosed) _readings.add(r);
      });
      _dropSub = source.disconnected.listen((_) {
        state = state.copyWith(
          status: BleStatus.error,
          error: 'Connection to ${source.name} was lost.',
        );
        _teardownSource();
      });
      await source.setSampleRate(ref.read(configProvider).sampleRateHz);
      state = state.copyWith(status: BleStatus.connected);
    } catch (e) {
      await _teardownSource();
      state = state.copyWith(
        status: BleStatus.error,
        error: 'Could not connect: $e',
        clearDevice: true,
      );
    }
  }

  Future<void> disconnect() async {
    await _teardownSource();
    state = state.copyWith(
      status: BleStatus.disconnected,
      clearDevice: true,
      isDemo: false,
      clearError: true,
    );
  }

  Future<void> _teardownSource() async {
    await _readSub?.cancel();
    await _dropSub?.cancel();
    _readSub = null;
    _dropSub = null;
    final s = _source;
    _source = null;
    await s?.stop();
  }
}

final bleControllerProvider =
    NotifierProvider<BleController, BleState>(BleController.new);
