// TFLite adapter template (intentionally commented out so the project builds
// on desktop and web, where tflite_flutter is not available).
//
// To use an on-device model on Android / iOS:
//   1. Add `tflite_flutter: ^0.11.0` to pubspec.yaml.
//   2. Put your converted model at assets/models/stress.tflite and declare
//      the asset in pubspec.yaml.
//   3. Uncomment the class below, keep the feature order identical to the
//      order used when training, and return it from MlService instead of
//      RuleBasedPredictor (see lib/services/ml_service.dart).
//
// import 'package:tflite_flutter/tflite_flutter.dart';
// import '../models/app_config.dart';
// import '../models/stress_result.dart';
// import 'ml_service.dart';
//
// class TflitePredictor implements StressPredictor {
//   TflitePredictor._(this._interpreter);
//   final Interpreter _interpreter;
//
//   static Future<TflitePredictor> load() async =>
//       TflitePredictor._(await Interpreter.fromAsset('assets/models/stress.tflite'));
//
//   // Must match the training column order.
//   static const _order = [
//     'gsr_mean', 'gsr_std', 'gsr_min', 'gsr_max', 'gsr_slope',
//     'hr_mean', 'hr_std', 'hr_min', 'hr_max', 'hr_slope',
//     'spo2_mean', 'spo2_std', 'spo2_min', 'spo2_max', 'spo2_slope',
//   ];
//
//   @override
//   String get sourceLabel => 'On-device TFLite';
//
//   @override
//   Future<Map<StressLevel, double>> predict({
//     required MlModel model,
//     required FeatureMap features,
//   }) async {
//     final input = [_order.map((k) => features[k] ?? 0.0).toList()];
//     final output = [List<double>.filled(3, 0)];
//     _interpreter.run(input, output);
//     final o = output[0];
//     return {
//       StressLevel.low: o[0],
//       StressLevel.moderate: o[1],
//       StressLevel.high: o[2],
//     };
//   }
// }
