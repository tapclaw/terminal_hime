import 'package:freezed_annotation/freezed_annotation.dart';

part 'relay_message.freezed.dart';
part 'relay_message.g.dart';

@freezed
abstract class RelayMessage with _$RelayMessage {
  const factory RelayMessage({
    required String id,
    required String sessionId,
    required String role,
    required String eventType,
    required Map<String, dynamic> event,
    required int time,
  }) = _RelayMessage;

  factory RelayMessage.fromJson(Map<String, dynamic> json) => _$RelayMessageFromJson(json);
}

enum RelaySessionStatus { scanning, pairing, connected, reconnecting, disconnected, error }
