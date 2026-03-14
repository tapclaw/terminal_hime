import 'package:freezed_annotation/freezed_annotation.dart';

part 'subscription_state.freezed.dart';

@freezed
abstract class SubscriptionState with _$SubscriptionState {
  const factory SubscriptionState({
    @Default(false) bool isLoading,
    @Default(false) bool isActive,
    @Default(false) bool trialAvailable,
    DateTime? expiresAt,
    String? activeProductId,
    String? errorMessage,
  }) = _SubscriptionState;
}
