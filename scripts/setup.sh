#!/usr/bin/env bash
# Generates the native platform folders and adds the Bluetooth / network
# permissions SEREN needs. Run once from the project root:  bash scripts/setup.sh
set -euo pipefail

command -v flutter >/dev/null || { echo "Flutter SDK not found on PATH."; exit 1; }

flutter create --project-name seren --org com.seren \
  --platforms=android,ios,web,windows,macos,linux .

python3 - <<'PY'
import re
from pathlib import Path

# ---- Android ---------------------------------------------------------------
m = Path("android/app/src/main/AndroidManifest.xml")
if m.exists():
    s = m.read_text()
    if "BLUETOOTH_SCAN" not in s:
        perms = """    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="false"/>
"""
        s = s.replace("<application", perms + "    <application", 1)
        m.write_text(s)
        print("patched", m)

# ---- iOS -------------------------------------------------------------------
p = Path("ios/Runner/Info.plist")
if p.exists():
    s = p.read_text()
    if "NSBluetoothAlwaysUsageDescription" not in s:
        add = """	<key>NSBluetoothAlwaysUsageDescription</key>
	<string>SEREN connects to your wearable sensor over Bluetooth.</string>
	<key>NSAppTransportSecurity</key>
	<dict><key>NSAllowsLocalNetworking</key><true/></dict>
"""
        s = s.replace("</dict>\n</plist>", add + "</dict>\n</plist>")
        p.write_text(s)
        print("patched", p)

# ---- macOS entitlements ----------------------------------------------------
for name in ("DebugProfile", "Release"):
    e = Path(f"macos/Runner/{name}.entitlements")
    if e.exists():
        s = e.read_text()
        if "device.bluetooth" not in s:
            add = """	<key>com.apple.security.device.bluetooth</key>
	<true/>
	<key>com.apple.security.network.client</key>
	<true/>
"""
            s = s.replace("</dict>\n</plist>", add + "</dict>\n</plist>")
            e.write_text(s)
            print("patched", e)
        i = Path("macos/Runner/Info.plist")
        t = i.read_text()
        if "NSBluetoothAlwaysUsageDescription" not in t:
            t = t.replace(
                "</dict>\n</plist>",
                "\t<key>NSBluetoothAlwaysUsageDescription</key>\n"
                "\t<string>SEREN connects to your wearable sensor over Bluetooth.</string>\n"
                "</dict>\n</plist>",
            )
            i.write_text(t)
PY

flutter pub get
echo
echo "Done. Run:  flutter run            (pick a device)"
echo "            flutter run -d chrome  (web: needs Chrome with Web Bluetooth)"
