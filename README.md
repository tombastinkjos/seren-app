# SEREN

Real-time stress monitoring app (Flutter) for an ESP32-S3 wearable that streams
GSR/EDA, heart rate and SpO2 over BLE.

```
MAX30102 --I2C--> ESP32-S3 <--ADC GPIO4-- Grove GSR
                     | BLE notify (6-byte packet)
                     v
                Flutter app -> charts, running averages -> ML analysis -> Low / Moderate / High
```

## Quick start

1. Install Flutter (3.27 or newer).
2. From this folder: `bash scripts/setup.sh`
   This runs `flutter create` for all platforms, adds the Bluetooth/network
   permissions, and runs `flutter pub get`. (On Windows, run it in Git Bash/WSL,
   or run `flutter create --project-name seren --platforms=android,ios,web,windows .`
   and add the permissions listed in the script by hand.)
3. `flutter run` (or `flutter run -d chrome`, `-d windows`, ...).
4. No hardware yet? Tap **Connect -> Use demo simulator**. Simulated data is
   labelled as such in the UI.

BLE support depends on the platform: Android, iOS and macOS work out of the box;
Windows/Linux need a recent `flutter_blue_plus` backend; web needs a
Web-Bluetooth browser (Chrome/Edge) and HTTPS or localhost.

## BLE contract (firmware <-> app)

| Item | UUID |
|---|---|
| Service | `5e7e0001-6f5a-4b8e-9c1d-2a3b4c5d6e7f` |
| Data (notify) | `5e7e0002-...` |
| Config (write, 1 byte = sample rate Hz) | `5e7e0003-...` |

Data packet, 6 bytes little-endian: `uint16 gsr*100 (uS)`, `uint16 bpm*10`,
`uint16 spo2*10`. A value of 0 for bpm/spo2 means "no valid reading" (plotted as
a gap). A CSV text payload `gsr,bpm,spo2` is also accepted. The device should
advertise a name starting with `SEREN`. Reference firmware:
`firmware/seren_ble/seren_ble.ino` (not hardware-tested; calibrate GSR and verify
SpO2 against a reference device).

## Project layout

```
lib/
  core/        theme, breakpoints, constants (UUIDs, limits)
  models/      readings, config, stress result
  services/    BLE, demo simulator, ML (backend + fallback), storage
  providers/   Riverpod controllers: ble, signals, analysis, config, settings
  ui/          app shell (drawer), screens, chart/connection/gauge widgets
backend/       Flask inference API + training script
firmware/      ESP32-S3 Arduino sketch
test/          packet parser + feature extraction tests
```

## How it works

- **Plotting starts only after connection.** The signal controller ignores data
  unless the BLE state is `connected`, and resets on every new connection.
- **Smooth, bounded memory.** Each chart keeps a 300-point ring buffer; UI
  updates are throttled to ~10 Hz regardless of sampling rate; the raw analysis
  log is capped at 30,000 samples; all subscriptions/timers are cancelled on
  dispose.
- **Running average** is over the whole session (valid samples only), not just the
  visible window.
- **Analysis.** The last N seconds (Configuration -> window) are reduced to
  mean/std/min/max/slope per enabled signal and sent to the model. Runs
  manually ("Analyse now") or automatically every N seconds.

## ML models: read this

The app does **not** ship trained models.

- **Python backend (recommended):** train with `backend/train.py` on your own
  labelled data, run `python backend/app.py`, then enter
  `http://<your-ip>:8000` under Configuration. The model dropdown picks which
  file is used (`random_forest`, `xgboost`, `svm`). Feature names/order must match
  between training and the app (see `FeatureExtractor`).
- **No backend configured:** a small rule-based placeholder is used so the app
  works end to end. It is not a trained model, and the Prediction page says so.
- **On-device TFLite:** template in `lib/services/tflite_predictor.dart`.

Outputs are wellness indications, not medical diagnoses.

## Tests

`flutter test`
