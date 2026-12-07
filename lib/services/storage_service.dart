import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/app_config.dart';
import '../models/stress_result.dart';

/// Thin wrapper over SharedPreferences for config, profile and history.
class StorageService {
  StorageService(this._prefs);

  final SharedPreferences _prefs;

  AppConfig loadConfig() => AppConfig.decode(_prefs.getString(StorageKeys.config));

  Future<void> saveConfig(AppConfig c) =>
      _prefs.setString(StorageKeys.config, c.encode());

  ThemeMode loadThemeMode() {
    final s = _prefs.getString(StorageKeys.themeMode);
    return ThemeMode.values.firstWhere(
      (m) => m.name == s,
      orElse: () => ThemeMode.light,
    );
  }

  Future<void> saveThemeMode(ThemeMode m) =>
      _prefs.setString(StorageKeys.themeMode, m.name);

  String loadProfileName() => _prefs.getString(StorageKeys.profileName) ?? '';
  int? loadProfileAge() => _prefs.getInt(StorageKeys.profileAge);

  Future<void> saveProfile({required String name, int? age}) async {
    await _prefs.setString(StorageKeys.profileName, name);
    if (age == null) {
      await _prefs.remove(StorageKeys.profileAge);
    } else {
      await _prefs.setInt(StorageKeys.profileAge, age);
    }
  }

  List<StressResult> loadHistory() {
    final raw = _prefs.getString(StorageKeys.history);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => StressResult.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<StressResult> items) => _prefs.setString(
        StorageKeys.history,
        jsonEncode(items.map((e) => e.toJson()).toList()),
      );
}
