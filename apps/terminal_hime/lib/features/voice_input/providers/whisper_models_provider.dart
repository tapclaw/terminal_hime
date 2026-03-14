import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whisper_ggml/whisper_ggml.dart';
import '../models/whisper_model_info.dart';

part 'whisper_models_provider.g.dart';

const _kActiveModel = 'whisper_active_model';

@Riverpod(keepAlive: true)
class WhisperModels extends _$WhisperModels {
  @override
  List<WhisperModelInfo> build() {
    Future.microtask(_scanModels);
    return kWhisperModels;
  }

  Future<void> _scanModels() async {
    debugPrint('[Whisper] Scanning models...');
    final dir = await WhisperController.getModelDir();
    debugPrint('[Whisper] Model dir: $dir');
    final prefs = await SharedPreferences.getInstance();
    final activeName = prefs.getString(_kActiveModel);

    state = [
      for (final model in kWhisperModels)
        () {
          final path = '$dir/ggml-${model.name}.bin';
          final exists = File(path).existsSync();
          debugPrint('[Whisper] ${model.name}: exists=$exists, path=$path');
          return model.copyWith(
            state: exists
                ? ModelDownloadState.downloaded
                : ModelDownloadState.notDownloaded,
            localPath: exists ? path : null,
          );
        }(),
    ];

    debugPrint('[Whisper] Active model: $activeName');
    if (activeName == null) {
      final first = state
          .where((m) => m.state == ModelDownloadState.downloaded)
          .firstOrNull;
      if (first != null) {
        await prefs.setString(_kActiveModel, first.name);
        debugPrint('[Whisper] Auto-selected: ${first.name}');
      }
    }
  }

  /// Download a Whisper model manually from hf-mirror.com (HuggingFace 镜像).
  /// whisper_ggml 内置的 downloadModel() 用的是 huggingface.co，国内连不上。
  /// 我们手动下载到 WhisperController.getModelDir() 对应的目录，
  /// 这样 transcribe() 能直接找到模型文件。
  Future<void> downloadModel(String name) async {
    debugPrint('[Whisper] downloadModel("$name") called');
    _updateModel(
      name,
      (m) => m.copyWith(
        state: ModelDownloadState.downloading,
        downloadProgress: 0.0,
      ),
    );

    try {
      final dir = await WhisperController.getModelDir();
      final path = '$dir/ggml-$name.bin';
      debugPrint('[Whisper] Target path: $path');

      // 使用 hf-mirror.com 镜像下载
      final url =
          'https://hf-mirror.com/ggerganov/whisper.cpp/resolve/main/ggml-$name.bin';
      debugPrint('[Whisper] Downloading from: $url');

      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 30);
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();

      debugPrint('[Whisper] Response status: ${response.statusCode}');
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final totalBytes = response.contentLength;
      debugPrint('[Whisper] Content-Length: $totalBytes');
      var receivedBytes = 0;
      final file = File(path);
      final sink = file.openWrite();

      await for (final chunk in response) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          final progress = receivedBytes / totalBytes;
          _updateModel(name, (m) => m.copyWith(downloadProgress: progress));
          // 每 10% 打一次 log
          if ((receivedBytes * 10 ~/ totalBytes) !=
              ((receivedBytes - chunk.length) * 10 ~/ totalBytes)) {
            debugPrint(
              '[Whisper] Progress: ${(progress * 100).toStringAsFixed(1)}%'
              ' ($receivedBytes / $totalBytes)',
            );
          }
        }
      }

      await sink.close();
      client.close();

      final size = file.lengthSync();
      debugPrint('[Whisper] Download done, file size: $size bytes');

      if (size < 1024) {
        throw Exception('Downloaded file is too small ($size bytes)');
      }

      _updateModel(
        name,
        (m) => m.copyWith(
          state: ModelDownloadState.downloaded,
          downloadProgress: 1.0,
          localPath: path,
        ),
      );
      debugPrint('[Whisper] ✓ Model "$name" ready at $path');

      // Auto-select if none selected
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_kActiveModel) == null) {
        await prefs.setString(_kActiveModel, name);
        debugPrint('[Whisper] Auto-selected as active model');
      }
    } catch (e, st) {
      debugPrint('[Whisper] Download FAILED: $e');
      debugPrint('[Whisper] Stack trace: $st');

      // Clean up partial file
      try {
        final dir = await WhisperController.getModelDir();
        final file = File('$dir/ggml-$name.bin');
        if (file.existsSync()) file.deleteSync();
        debugPrint('[Whisper] Cleaned up partial file');
      } catch (_) {}

      _updateModel(
        name,
        (m) =>
            m.copyWith(state: ModelDownloadState.error, downloadProgress: 0.0),
      );
    }
  }

  Future<void> deleteModel(String name) async {
    debugPrint('[Whisper] deleteModel("$name")');
    final dir = await WhisperController.getModelDir();
    final path = '$dir/ggml-$name.bin';
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
      debugPrint('[Whisper] Deleted: $path');
    }

    _updateModel(
      name,
      (m) => m.copyWith(
        state: ModelDownloadState.notDownloaded,
        downloadProgress: 0.0,
        localPath: null,
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_kActiveModel) == name) {
      await prefs.remove(_kActiveModel);
      debugPrint('[Whisper] Cleared active model');
    }
  }

  Future<void> setActiveModel(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kActiveModel, name);
  }

  void _updateModel(
    String name,
    WhisperModelInfo Function(WhisperModelInfo) updater,
  ) {
    state = [
      for (final m in state)
        if (m.name == name) updater(m) else m,
    ];
  }
}

/// Provides the currently selected Whisper model name.
@riverpod
Future<String?> activeWhisperModel(Ref ref) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(_kActiveModel);
}
