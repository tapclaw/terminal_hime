import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terminal_core/terminal_core.dart';

import '../models/app_settings.dart';

part 'settings_provider.g.dart';

const _kFontSize = 'settings_fontSize';
const _kThemeName = 'settings_themeName';
const _kSpeechEngine = 'settings_speechEngine';
const _kWhisperModel = 'whisper_active_model';

@Riverpod(keepAlive: true)
class SettingsNotifier extends _$SettingsNotifier {
  SharedPreferences? _prefs;

  @override
  AppSettings build() {
    // Kick off async load; defaults used until complete.
    Future.microtask(_load);
    return const AppSettings();
  }

  Future<void> _load() async {
    _prefs = await SharedPreferences.getInstance();
    state = AppSettings(
      fontSize: _prefs!.getDouble(_kFontSize) ?? 14.0,
      themeName: _prefs!.getString(_kThemeName) ?? 'Tokyo Night',
      speechEngine: _prefs!.getString(_kSpeechEngine) ?? 'system',
      whisperModel: _prefs!.getString(_kWhisperModel) ?? 'tiny',
    );
  }

  Future<void> setFontSize(double size) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setDouble(_kFontSize, size);
    state = state.copyWith(fontSize: size);
  }

  Future<void> setThemeName(String name) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_kThemeName, name);
    state = state.copyWith(themeName: name);
  }

  Future<void> setSpeechEngine(String engine) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_kSpeechEngine, engine);
    state = state.copyWith(speechEngine: engine);
  }

  Future<void> setWhisperModel(String model) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_kWhisperModel, model);
    state = state.copyWith(whisperModel: model);
  }
}

/// Maps the current theme name to a [TerminalTheme].
@riverpod
TerminalTheme terminalTheme(Ref ref) {
  final settings = ref.watch(settingsNotifierProvider);
  return switch (settings.themeName) {
    'Solarized Dark' => TerminalTheme.solarizedDark,
    _ => TerminalTheme.tokyoNight,
  };
}
