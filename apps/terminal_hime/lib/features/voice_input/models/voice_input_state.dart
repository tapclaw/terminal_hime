import 'package:freezed_annotation/freezed_annotation.dart';

part 'voice_input_state.freezed.dart';

enum VoiceInputStatus { idle, listening, processing, done, error }

@freezed
abstract class VoiceInputState with _$VoiceInputState {
  const factory VoiceInputState({
    @Default(VoiceInputStatus.idle) VoiceInputStatus status,
    String? transcribedText,
    String? errorMessage,
  }) = _VoiceInputState;
}
