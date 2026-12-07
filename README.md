# SEREN
### Real-Time Physiological Signal-Based Stress Monitoring System

SEREN is a real-time stress monitoring application developed using Flutter for an ESP32-S3-based wearable device. It collects and monitors physiological signals, including **Galvanic Skin Response (GSR/EDA), Heart Rate (BPM), and Blood Oxygen Saturation (SpO₂)** through Bluetooth Low Energy (BLE) communication.

The application provides real-time signal visualization, running averages, and machine learning-based stress analysis, classifying stress levels into **Low, Moderate, and High**.

## System Architecture

```text
MAX30102 --I2C--> ESP32-S3 <--ADC GPIO4-- Grove GSR
                     |
                  BLE Notify
                (6-byte packet)
                     |
                     v
                Flutter App
                     |
              Real-Time Charts
                     |
              Running Averages
                     |
                ML Analysis
                     |
                     v
          Low / Moderate / High
```

## Quick Start

### Prerequisites

- Flutter SDK 3.27 or newer.

### Installation and Setup

1. Install Flutter (version 3.27 or newer).
2. Navigate to the project directory.
3. Run the setup script:

   ```bash
   bash scripts/setup.sh
   ```

   This script performs the following operations:
   - Creates the Flutter project for all supported platforms.
   - Adds the required Bluetooth and network permissions.
   - Installs Flutter dependencies using `flutter pub get`.

   **Windows users:** Run the script using Git Bash or WSL. Alternatively, execute the following command:

   ```bash
   flutter create --project-name seren --platforms=android,ios,web,windows .
   ```

   Add the permissions listed in the setup script manually.

4. Launch the application:

   ```bash
   flutter run
   ```

   Alternatively, specify a target platform:

   ```bash
   flutter run -d chrome
   flutter run -d windows
   ```

### Demo Mode

The application can be tested without physical hardware.

Navigate to:

**Connect → Use demo simulator**

Simulated sensor data is clearly labelled in the application interface.

### Platform Compatibility

BLE support varies depending on the target platform:

- **Android, iOS, and macOS:** Supported out of the box.
- **Windows/Linux:** Require a recent `flutter_blue_plus` backend.
- **Web:** Requires a Web Bluetooth-compatible browser (Chrome/Edge) and HTTPS or localhost.

---

## BLE Communication Protocol

The following BLE contract defines the communication between the ESP32-S3 firmware and the Flutter application.

### BLE Service and Characteristic UUIDs

| Component | UUID |
|---|---|
| Service | `5e7e0001-6f5a-4b8e-9c1d-2a3b4c5d6e7f` |
| Data (Notify) | `5e7e0002-...` |
| Config (Write) | `5e7e0003-...` |

The configuration characteristic accepts a **1-byte value representing the sampling rate in Hz**.

### Data Packet Format

Sensor readings are transmitted using a **6-byte little-endian data packet**.

| Field | Data Format | Description |
|---|---|---|
| GSR | `uint16` | GSR × 100 (µS) |
| Heart Rate | `uint16` | BPM × 10 |
| SpO₂ | `uint16` | SpO₂ × 10 |

**Additional protocol details:**

- A value of `0` for BPM or SpO₂ indicates that no valid reading is available. Such values are plotted as gaps.
- CSV text payloads in the format `gsr,bpm,spo2` are also supported.
- The ESP32-S3 device should advertise a BLE name starting with `SEREN`.

### Reference Firmware

The reference firmware is available at:

`firmware/seren_ble/seren_ble.ino`

**Note:** The reference firmware has not been hardware-tested. GSR calibration and SpO₂ readings should be verified against a reference device.

---

## Project Structure

```text
SEREN/
│
├── lib/
│   ├── core/          # Theme, breakpoints, constants (UUIDs, limits)
│   ├── models/        # Readings, configuration, stress results
│   ├── services/      # BLE, demo simulator, ML (backend + fallback), storage
│   ├── providers/     # Riverpod controllers: BLE, signals, analysis,
│   │                  # configuration, settings
│   └── ui/            # App shell (drawer), screens, chart,
│                      # connection and gauge widgets
│
├── backend/           # Flask inference API and training script
│
├── firmware/          # ESP32-S3 Arduino sketch
│
└── test/              # Packet parser and feature extraction tests
```

---

## How It Works

### 1. Real-Time Signal Plotting

- Signal plotting starts only after a successful BLE connection.
- The signal controller ignores incoming data unless the BLE connection state is `connected`.
- Signal data is reset whenever a new connection is established.

### 2. Memory Management and Performance

- Each chart maintains a **300-point ring buffer**.
- UI updates are throttled to approximately **10 Hz**, regardless of the sampling rate.
- The raw analysis log is capped at **30,000 samples**.
- All subscriptions and timers are cancelled during disposal.

### 3. Running Average Calculation

Running averages are calculated across the entire session using valid samples only, rather than being restricted to the currently visible chart window.

### 4. Machine Learning Analysis

- The application analyses the most recent N seconds of sensor data, based on the configured analysis window.
- Statistical features are extracted for each enabled signal:
  - Mean
  - Standard deviation
  - Minimum
  - Maximum
  - Slope
- Extracted features are sent to the machine learning model for stress analysis.
- Analysis can be triggered manually using **Analyse now** or performed automatically at configured N-second intervals.

---

## Machine Learning Models

**Important:** The application does not include pre-trained machine learning models.

SEREN supports the following approaches for stress prediction:

### 1. Python Backend (Recommended)

The Python backend provides machine learning-based stress inference.

Setup procedure:

1. Train the model using your own labelled dataset with:

   ```bash
   python backend/train.py
   ```

2. Start the Flask backend:

   ```bash
   python backend/app.py
   ```

3. Navigate to **Configuration** in the application.
4. Enter the backend URL:

   ```text
   http://<your-ip>:8000
   ```

5. Select the required model using the model dropdown.

Supported model options:

- Random Forest (`random_forest`)
- XGBoost (`xgboost`)
- Support Vector Machine (`svm`)

**Important:** Feature names and their ordering must match between the training script and the application. Refer to `FeatureExtractor` for the corresponding feature definitions.

### 2. Rule-Based Fallback

When no backend is configured, the application uses a small rule-based placeholder.

- Allows the application to function end to end without a configured ML backend.
- The Prediction page clearly indicates that the result is not generated by a trained model.

### 3. On-Device TensorFlow Lite

An on-device TensorFlow Lite implementation template is available at:

`lib/services/tflite_predictor.dart`

### Disclaimer

SEREN provides wellness indications and is not intended to provide medical diagnoses.

---

## Testing

Run the Flutter test suite using:

```bash
flutter test
```

The test directory includes:

- BLE packet parser tests.
- Feature extraction tests.

---

**SEREN – Real-Time Physiological Signal-Based Stress Detection and Monitoring System**
