import 'package:connection_manager/connection_manager.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'saved_connection.freezed.dart';
part 'saved_connection.g.dart';

@freezed
abstract class SavedConnection with _$SavedConnection {
  const factory SavedConnection({
    required String id,
    required String label,
    required String host,
    @Default(22) int port,
    required String username,
    @Default(ConnectionProtocol.ssh) ConnectionProtocol protocol,
    @Default(AuthMethod.password) AuthMethod authMethod,
    String? privateKeyId,
    DateTime? lastConnected,
    DateTime? createdAt,
    @Default(false) bool tmuxEnabled,
    @Default('terminal_hime') String tmuxSessionName,
  }) = _SavedConnection;

  factory SavedConnection.fromJson(Map<String, dynamic> json) =>
      _$SavedConnectionFromJson(json);
}
