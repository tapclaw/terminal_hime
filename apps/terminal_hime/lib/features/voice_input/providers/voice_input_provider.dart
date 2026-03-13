import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

import '../../settings/providers/settings_provider.dart';
import '../models/voice_input_state.dart';

part 'voice_input_provider.g.dart';

@riverpod
class VoiceInput extends _$VoiceInput {
  SpeechToText? _speech;
  AudioRecorder? _recorder;
  String? _recordingPath;

  @override
  VoiceInputState build() {
    ref.onDispose(_cleanup);
    return const VoiceInputState();
  }

  Future<void> startListening() async {
    final settings = ref.read(settingsNotifierProvider);
    final engine = settings.speechEngine;

    state = const VoiceInputState(status: VoiceInputStatus.listening);

    try {
      if (engine == 'whisper') {
        await _startWhisperRecording();
      } else {
        await _startSystemSpeech();
      }
    } catch (e) {
      state = VoiceInputState(
        status: VoiceInputStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> stopListening() async {
    final settings = ref.read(settingsNotifierProvider);
    final engine = settings.speechEngine;

    try {
      if (engine == 'whisper') {
        await _stopWhisperRecording();
      } else {
        await _stopSystemSpeech();
      }
    } catch (e) {
      state = VoiceInputState(
        status: VoiceInputStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  void clear() {
    state = const VoiceInputState();
  }

  // --- System Speech (Apple Speech Framework) ---

  Future<void> _startSystemSpeech() async {
    _speech ??= SpeechToText();
    final available = await _speech!.initialize();
    if (!available) {
      state = const VoiceInputState(
        status: VoiceInputStatus.error,
        errorMessage: 'Speech recognition not available',
      );
      return;
    }

    _speech!.listen(
      onResult: (result) {
        state = VoiceInputState(
          status: result.finalResult
              ? VoiceInputStatus.done
              : VoiceInputStatus.listening,
          transcribedText: result.recognizedWords,
        );
      },
      listenOptions: SpeechListenOptions(
        listenMode: ListenMode.dictation,
      ),
    );
  }

  Future<void> _stopSystemSpeech() async {
    await _speech?.stop();
    if (state.status == VoiceInputStatus.listening) {
      state = state.copyWith(status: VoiceInputStatus.done);
    }
  }

  // --- Whisper (Local Model via whisper_ggml) ---

  Future<void> _startWhisperRecording() async {
    _recorder ??= AudioRecorder();

    final tempDir = await getTemporaryDirectory();
    _recordingPath = '${tempDir.path}/voice_input.wav';

    await _recorder!.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: _recordingPath!,
    );
  }

  Future<void> _stopWhisperRecording() async {
    final path = await _recorder?.stop();
    if (path == null || !File(path).existsSync()) {
      state = const VoiceInputState(
        status: VoiceInputStatus.error,
        errorMessage: 'No audio recorded',
      );
      return;
    }

    state = const VoiceInputState(status: VoiceInputStatus.processing);

    final prefs = await SharedPreferences.getInstance();
    final modelName = prefs.getString('whisper_active_model') ?? 'tiny';
    debugPrint('[Whisper] Active model from prefs: $modelName');

    final whisperModel = switch (modelName) {
      'tiny' => WhisperModel.tiny,
      'small' => WhisperModel.small,
      'medium' => WhisperModel.medium,
      _ => WhisperModel.base,
    };

    final modelDir = await WhisperController.getModelDir();
    final modelPath = '$modelDir/ggml-${whisperModel.modelName}.bin';
    debugPrint('[Whisper] Model path: $modelPath');

    if (!File(modelPath).existsSync()) {
      debugPrint('[Whisper] Model file not found!');
      state = VoiceInputState(
        status: VoiceInputStatus.error,
        errorMessage: 'Model "$modelName" not downloaded',
      );
      File(path).deleteSync();
      return;
    }

    try {
      final stopwatch = Stopwatch()..start();

      // Use lower-level Whisper class directly with optimized params
      final whisper = Whisper(model: whisperModel);
      final result = await whisper.transcribe(
        transcribeRequest: TranscribeRequest(
          audio: path,
          language: 'auto',
          isNoTimestamps: true,
        ),
        modelPath: modelPath,
      );

      stopwatch.stop();
      debugPrint('[Whisper] Transcribe took ${stopwatch.elapsed}');

      final text = result.text.trim();
      debugPrint('[Whisper] Result: "$text"');

      state = VoiceInputState(
        status: text.isEmpty ? VoiceInputStatus.error : VoiceInputStatus.done,
        transcribedText: text.isEmpty ? null : text,
        errorMessage: text.isEmpty ? 'No speech detected' : null,
      );
    } catch (e) {
      debugPrint('[Whisper] Transcribe FAILED: $e');
      state = VoiceInputState(
        status: VoiceInputStatus.error,
        errorMessage: e.toString(),
      );
    } finally {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    }
  }

  Future<void> _cleanup() async {
    await _speech?.stop();
    await _recorder?.dispose();
    _recorder = null;
  }
}
