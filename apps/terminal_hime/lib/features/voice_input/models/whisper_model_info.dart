import 'package:freezed_annotation/freezed_annotation.dart';

part 'whisper_model_info.freezed.dart';
part 'whisper_model_info.g.dart';

enum ModelDownloadState { notDownloaded, downloading, downloaded, error }

@freezed
abstract class WhisperModelInfo with _$WhisperModelInfo {
  const factory WhisperModelInfo({
    required String name,
    required String displayName,
    required int sizeBytes,
    @Default(ModelDownloadState.notDownloaded) ModelDownloadState state,
    @Default(0.0) double downloadProgress,
    String? localPath,
  }) = _WhisperModelInfo;

  factory WhisperModelInfo.fromJson(Map<String, dynamic> json) =>
      _$WhisperModelInfoFromJson(json);
}

/// Available Whisper models with approximate sizes.
const kWhisperModels = [
  WhisperModelInfo(
    name: 'tiny',
    displayName: 'Tiny (75 MB)',
    sizeBytes: 75 * 1024 * 1024,
  ),
  WhisperModelInfo(
    name: 'base',
    displayName: 'Base (142 MB)',
    sizeBytes: 142 * 1024 * 1024,
  ),
  WhisperModelInfo(
    name: 'small',
    displayName: 'Small (466 MB)',
    sizeBytes: 466 * 1024 * 1024,
  ),
  WhisperModelInfo(
    name: 'medium',
    displayName: 'Medium (1.5 GB)',
    sizeBytes: 1536 * 1024 * 1024,
  ),
];
