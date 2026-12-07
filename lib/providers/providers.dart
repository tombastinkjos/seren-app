import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/ble_service.dart';
import '../services/ml_service.dart';
import '../services/storage_service.dart';

/// Overridden in main() once SharedPreferences has loaded.
final storageServiceProvider = Provider<StorageService>(
  (ref) => throw UnimplementedError('storageServiceProvider not overridden'),
);

final bleScannerProvider = Provider<BleScanner>((ref) => BleScanner());

final mlServiceProvider = Provider<MlService>((ref) => MlService());
