#include <Wire.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include "MAX30105.h"
#include "spo2_algorithm.h"
#include "heartRate.h"

// ==========================================
// PIN DEFINITIONS
// ==========================================
// Default pins configured for ESP32-S3:
// If using classic ESP32 (WROOM-32), standard I2C is SDA=21, SCL=22.
#define GSR_PIN 4
#define I2C_SDA 5
#define I2C_SCL 6

// ==========================================
// BLE SERVICE & CHARACTERISTIC UUIDs
// Must match lib/core/constants.dart in SEREN App:
// Service:  5e7e0001-6f5a-4b8e-9c1d-2a3b4c5d6e7f
// Data:     5e7e0002-6f5a-4b8e-9c1d-2a3b4c5d6e7f (Notify)
// Config:   5e7e0003-6f5a-4b8e-9c1d-2a3b4c5d6e7f (Write)
// ==========================================
#define SERVICE_UUID               "5e7e0001-6f5a-4b8e-9c1d-2a3b4c5d6e7f"
#define CHARACTERISTIC_DATA_UUID   "5e7e0002-6f5a-4b8e-9c1d-2a3b4c5d6e7f"
#define CHARACTERISTIC_CONFIG_UUID "5e7e0003-6f5a-4b8e-9c1d-2a3b4c5d6e7f"
#define DEVICE_NAME                "SEREN_ESP32"

// Set true to use the 6-byte binary packet contract (recommended: fast, low bandwidth, zero MTU issues)
// Set false to use CSV text payload: "gsr,bpm,spo2"
#define USE_BINARY_PACKET true

#define BUFFER_SIZE 100

// BLE Server & Characteristics
BLEServer* pServer = NULL;
BLECharacteristic* pDataCharacteristic = NULL;
BLECharacteristic* pConfigCharacteristic = NULL;

bool deviceConnected = false;
bool oldDeviceConnected = false;
unsigned long connectTime = 0;

// Configurable streaming rate (default 10 Hz)
uint8_t samplingRateHz = 10;
unsigned long notifyIntervalMs = 100;
unsigned long lastNotifyTime = 0;
unsigned long lastSerialPrintTime = 0;

// Sensors
MAX30105 particleSensor;
bool sensorFound = false;

// MAX30102 algorithm buffers
uint32_t irBuffer[BUFFER_SIZE];
uint32_t redBuffer[BUFFER_SIZE];
int bufferIndex = 0;
bool bufferFull = false;

int32_t spo2 = 0;
int8_t validSPO2 = 0;
int32_t algorithmHR = 0;
int8_t validHR = 0;

// Beat detection
const byte RATE_SIZE = 4;
byte rates[RATE_SIZE] = {0};
byte rateSpot = 0;
unsigned long lastBeat = 0;
float beatsPerMinute = 0;
int beatAvg = 0;

// ==========================================
// BLE CALLBACKS
// ==========================================
class MyServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* pServer) override {
    deviceConnected = true;
    connectTime = millis();
    Serial.println("[BLE] Client connected successfully!");
  }

  void onDisconnect(BLEServer* pServer) override {
    deviceConnected = false;
    Serial.println("[BLE] Client disconnected!");
  }
};

// Handle configuration writes from the app (e.g. sample rate in Hz)
class ConfigCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* pCharacteristic) override {
    String value = pCharacteristic->getValue().c_str();
    if (value.length() > 0) {
      uint8_t newRate = (uint8_t)value[0];
      if (newRate >= 1 && newRate <= 100) {
        samplingRateHz = newRate;
        notifyIntervalMs = 1000 / samplingRateHz;
        Serial.print("[BLE] Config update: sampling rate set to ");
        Serial.print(samplingRateHz);
        Serial.print(" Hz (interval ");
        Serial.print(notifyIntervalMs);
        Serial.println(" ms)");
      }
    }
  }
};

// ==========================================
// SETUP
// ==========================================
void setup() {
  Serial.begin(115200);
  delay(100);

  Serial.println("\n--- SEREN ESP32 Firmware Starting ---");

  analogReadResolution(12);
  pinMode(GSR_PIN, INPUT);

  Wire.begin(I2C_SDA, I2C_SCL);
  Wire.setTimeOut(3000);

  // Initialize MAX30102 / MAX30105 sensor
  // Do NOT block with infinite loop if disconnected - allow BLE and GSR to operate
  if (!particleSensor.begin(Wire, I2C_SPEED_FAST)) {
    Serial.println("[WARN] MAX30102 sensor not found on I2C bus!");
    Serial.println("[WARN] Check SDA/SCL wiring and 3.3V power.");
    Serial.println("[INFO] Continuing boot: BLE and GSR will still work. Will retry sensor in background.");
    sensorFound = false;
  } else {
    sensorFound = true;
    particleSensor.setup(60, 4, 2, 100, 411, 4096);
    particleSensor.setPulseAmplitudeRed(0x1F);
    particleSensor.setPulseAmplitudeIR(0x1F);
    particleSensor.setPulseAmplitudeGreen(0);
    Serial.println("[OK] MAX30102 sensor initialized successfully.");
  }

  // Initialize BLE Device
  BLEDevice::init(DEVICE_NAME);

  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new MyServerCallbacks());

  BLEService* pService = pServer->createService(SERVICE_UUID);

  // Data Characteristic (Read + Notify)
  pDataCharacteristic = pService->createCharacteristic(
    CHARACTERISTIC_DATA_UUID,
    BLECharacteristic::PROPERTY_READ |
    BLECharacteristic::PROPERTY_NOTIFY
  );
  pDataCharacteristic->addDescriptor(new BLE2902());

  // Config Characteristic (Read + Write)
  pConfigCharacteristic = pService->createCharacteristic(
    CHARACTERISTIC_CONFIG_UUID,
    BLECharacteristic::PROPERTY_READ |
    BLECharacteristic::PROPERTY_WRITE
  );
  pConfigCharacteristic->setCallbacks(new ConfigCallbacks());

  // Initial characteristic value (binary or CSV)
#if USE_BINARY_PACKET
  uint8_t initialPacket[6] = {0, 0, 0, 0, 0, 0};
  pDataCharacteristic->setValue(initialPacket, 6);
#else
  pDataCharacteristic->setValue("0.0,0.0,0.0");
#endif

  pService->start();

  // Configure BLE Advertising
  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  
  // Connection stability parameters for iOS / Android
  pAdvertising->setMinPreferred(0x06); // 7.5ms
  pAdvertising->setMaxPreferred(0x12); // 22.5ms

  BLEDevice::startAdvertising();

  Serial.println("[OK] SEREN BLE Server started.");
  Serial.print("[INFO] Advertising as '");
  Serial.print(DEVICE_NAME);
  Serial.println("' with Service UUID: " SERVICE_UUID);
  Serial.println("Waiting for SEREN App connection...\n");
}

// ==========================================
// LOOP
// ==========================================
void loop() {
  unsigned long currentMillis = millis();

  // Retry sensor init if initially disconnected
  if (!sensorFound) {
    static unsigned long lastSensorRetry = 0;
    if (currentMillis - lastSensorRetry >= 4000) {
      lastSensorRetry = currentMillis;
      if (particleSensor.begin(Wire, I2C_SPEED_FAST)) {
        sensorFound = true;
        particleSensor.setup(60, 4, 2, 100, 411, 4096);
        particleSensor.setPulseAmplitudeRed(0x1F);
        particleSensor.setPulseAmplitudeIR(0x1F);
        particleSensor.setPulseAmplitudeGreen(0);
        Serial.println("[OK] MAX30102 sensor detected and initialized!");
      }
    }
  }

  // Drain MAX30102 FIFO if sensor is available
  if (sensorFound) {
    particleSensor.check();

    while (particleSensor.available()) {
      uint32_t ir = particleSensor.getFIFOIR();
      uint32_t red = particleSensor.getFIFORed();

      particleSensor.nextSample();

      // Finger detected check (IR > 50,000)
      if (ir > 50000) {
        if (checkForBeat(ir)) {
          unsigned long nowBeat = millis();

          if (lastBeat != 0) {
            unsigned long delta = nowBeat - lastBeat;

            if (delta > 0) {
              beatsPerMinute = 60000.0f / delta;

              if (beatsPerMinute > 30 && beatsPerMinute < 220) {
                rates[rateSpot] = (byte)beatsPerMinute;
                rateSpot = (rateSpot + 1) % RATE_SIZE;

                int total = 0;
                int count = 0;

                for (byte i = 0; i < RATE_SIZE; i++) {
                  if (rates[i] > 0) {
                    total += rates[i];
                    count++;
                  }
                }

                beatAvg = count > 0 ? total / count : 0;
              }
            }
          }

          lastBeat = nowBeat;
        }
      } else {
        // No finger on sensor - reset readings
        beatAvg = 0;
        lastBeat = 0;
        validSPO2 = 0;
        validHR = 0;
        for (byte i = 0; i < RATE_SIZE; i++) {
          rates[i] = 0;
        }
      }

      // Store samples for Maxim algorithm
      irBuffer[bufferIndex] = ir;
      redBuffer[bufferIndex] = red;
      bufferIndex++;

      if (bufferIndex >= BUFFER_SIZE) {
        bufferFull = true;

        maxim_heart_rate_and_oxygen_saturation(
          irBuffer,
          BUFFER_SIZE,
          redBuffer,
          &spo2,
          &validSPO2,
          &algorithmHR,
          &validHR
        );

        memmove(
          irBuffer,
          irBuffer + 25,
          (BUFFER_SIZE - 25) * sizeof(uint32_t)
        );

        memmove(
          redBuffer,
          redBuffer + 25,
          (BUFFER_SIZE - 25) * sizeof(uint32_t)
        );

        bufferIndex = BUFFER_SIZE - 25;
      }
    }
  }

  // Transmit BLE data on a non-blocking timer
  // Allow a 1-second stabilization window after connection before streaming notifications
  bool gracePeriodPassed = (currentMillis - connectTime >= 1000);

  if (deviceConnected && gracePeriodPassed && (currentMillis - lastNotifyTime >= notifyIntervalMs)) {
    lastNotifyTime = currentMillis;

    // Read GSR (average 4 samples for lower ADC noise)
    int sensorSum = 0;
    for (int i = 0; i < 4; i++) {
      sensorSum += analogRead(GSR_PIN);
    }
    int sensorValue = sensorSum / 4;
    int mappedValue = sensorValue / 4;

    if (mappedValue >= 512) {
      mappedValue = 511;
    }

    float resistance =
      ((1024.0f + 2.0f * mappedValue) * 10000.0f) /
      (512.0f - mappedValue);

    float conductance = 0.0f;
    if (resistance > 0.0f) {
      conductance = (1.0f / resistance) * 1000000.0f;
    }
    if (conductance < 0.0f) {
      conductance = 0.0f;
    }

    // Determine Heart Rate
    float hr = 0.0f;
    if (beatAvg > 0) {
      hr = (float)beatAvg;
    } else if (validHR && algorithmHR > 30 && algorithmHR < 220) {
      hr = (float)algorithmHR;
    }

    // Determine SpO2
    float oxygen = 0.0f;
    if (bufferFull && validSPO2 && spo2 >= 70 && spo2 <= 100) {
      oxygen = (float)spo2;
    }

#if USE_BINARY_PACKET
    // 6-byte little-endian packet:
    // uint16 gsr  (microsiemens x 100)
    // uint16 bpm  (BPM x 10, 0 = invalid)
    // uint16 spo2 (percent x 10, 0 = invalid)
    uint16_t gsrRaw = (uint16_t)constrain(conductance * 100.0f, 0.0f, 65535.0f);
    uint16_t hrRaw = (uint16_t)constrain(hr * 10.0f, 0.0f, 65535.0f);
    uint16_t spo2Raw = (uint16_t)constrain(oxygen * 10.0f, 0.0f, 65535.0f);

    uint8_t packet[6];
    packet[0] = (uint8_t)(gsrRaw & 0xFF);
    packet[1] = (uint8_t)((gsrRaw >> 8) & 0xFF);
    packet[2] = (uint8_t)(hrRaw & 0xFF);
    packet[3] = (uint8_t)((hrRaw >> 8) & 0xFF);
    packet[4] = (uint8_t)(spo2Raw & 0xFF);
    packet[5] = (uint8_t)((spo2Raw >> 8) & 0xFF);

    pDataCharacteristic->setValue(packet, 6);
    pDataCharacteristic->notify();
#else
    // CSV text fallback format: "gsr,bpm,spo2"
    char payload[48];
    snprintf(
      payload,
      sizeof(payload),
      "%.2f,%.1f,%.1f",
      conductance,
      hr,
      oxygen
    );

    pDataCharacteristic->setValue(
      (uint8_t*)payload,
      strlen(payload)
    );
    pDataCharacteristic->notify();
#endif

    // Log to Serial Monitor at a controlled rate (~2 Hz) to prevent serial flooding
    if (currentMillis - lastSerialPrintTime >= 500) {
      lastSerialPrintTime = currentMillis;
      Serial.print("GSR: ");
      Serial.print(conductance, 2);
      Serial.print(" uS | HR: ");
      if (hr > 0) {
        Serial.print(hr, 1);
        Serial.print(" BPM");
      } else {
        Serial.print("--");
      }
      Serial.print(" | SpO2: ");
      if (oxygen > 0) {
        Serial.print(oxygen, 1);
        Serial.println("%");
      } else {
        Serial.println("--");
      }
    }
  }

  // Handle re-advertising after disconnect cleanly
  if (!deviceConnected && oldDeviceConnected) {
    delay(500); // Give the BT stack a moment to reset
    BLEDevice::startAdvertising();
    Serial.println("[BLE] Restarted advertising. Ready for reconnection...");
    oldDeviceConnected = deviceConnected;
  }

  if (deviceConnected && !oldDeviceConnected) {
    oldDeviceConnected = deviceConnected;
  }
}
