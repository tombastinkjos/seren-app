import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.light,
    this.profileName = '',
    this.profileAge,
  });

  final ThemeMode themeMode;
  final String profileName;
  final int? profileAge;

  SettingsState copyWith({
    ThemeMode? themeMode,
    String? profileName,
    int? profileAge,
    bool clearAge = false,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      profileName: profileName ?? this.profileName,
      profileAge: clearAge ? null : (profileAge ?? this.profileAge),
    );
  }
}

class SettingsController extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final s = ref.read(storageServiceProvider);
    return SettingsState(
      themeMode: s.loadThemeMode(),
      profileName: s.loadProfileName(),
      profileAge: s.loadProfileAge(),
    );
  }

  void setDark(bool dark) {
    final mode = dark ? ThemeMode.dark : ThemeMode.light;
    state = state.copyWith(themeMode: mode);
    ref.read(storageServiceProvider).saveThemeMode(mode);
  }

  void saveProfile({required String name, int? age}) {
    state = state.copyWith(
      profileName: name,
      profileAge: age,
      clearAge: age == null,
    );
    ref.read(storageServiceProvider).saveProfile(name: name, age: age);
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, SettingsState>(SettingsController.new);

/// Index of the selected drawer destination.
class NavIndex extends Notifier<int> {
  @override
  int build() => 0;

  void select(int i) => state = i;
}

final navIndexProvider = NotifierProvider<NavIndex, int>(NavIndex.new);
