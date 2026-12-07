import 'package:flutter_test/flutter_test.dart';
import 'package:seren/models/app_config.dart';
import 'package:seren/models/sensor_sample.dart';
import 'package:seren/services/ble_service.dart';
import 'package:seren/services/ml_service.dart';

void main() {
  group('SerenPacketParser', () {
    test('decodes the 6-byte binary packet', () {
      // gsr 5.25 uS -> 525 = 0x020D, bpm 72.0 -> 720 = 0x02D0, spo2 98.5 -> 985 = 0x03D9
      final r = SerenPacketParser.parse([0x0D, 0x02, 0xD0, 0x02, 0xD9, 0x03])!;
      expect(r.gsr, closeTo(5.25, 1e-9));
      expect(r.bpm, closeTo(72.0, 1e-9));
      expect(r.spo2, closeTo(98.5, 1e-9));
    });

    test('zero bpm / spo2 means no valid reading', () {
      final r = SerenPacketParser.parse([0x0D, 0x02, 0, 0, 0, 0])!;
      expect(r.bpm.isNaN, isTrue);
      expect(r.spo2.isNaN, isTrue);
    });

    test('decodes CSV text', () {
      final r = SerenPacketParser.parse('4.2,70,97.5'.codeUnits)!;
      expect(r.gsr, 4.2);
      expect(r.bpm, 70);
      expect(r.spo2, 97.5);
    });

    test('rejects short or garbage packets', () {
      expect(SerenPacketParser.parse([]), isNull);
      expect(SerenPacketParser.parse([1, 2, 3]), isNull);
      expect(SerenPacketParser.parse('a,b,c'.codeUnits), isNull);
    });
  });

  group('FeatureExtractor', () {
    final window = [
      for (var i = 0; i < 20; i++)
        SensorSample(t: i.toDouble(), gsr: 4 + i * 0.1, bpm: 70, spo2: 98),
    ];

    test('computes stats for enabled signals only', () {
      final f = FeatureExtractor.extract(
        window,
        const AppConfig(useGsr: true, useHr: false, useSpo2: false),
      );
      expect(f.keys.every((k) => k.startsWith('gsr_')), isTrue);
      expect(f['gsr_slope'], closeTo(0.1, 1e-9));
      expect(f['gsr_min'], 4);
    });

    test('ignores NaN readings', () {
      final w = [
        for (var i = 0; i < 10; i++)
          SensorSample(
              t: i.toDouble(), gsr: 5, bpm: i.isEven ? double.nan : 80, spo2: 98),
      ];
      final f = FeatureExtractor.extract(w, const AppConfig());
      expect(f['hr_mean'], 80);
    });
  });
}
