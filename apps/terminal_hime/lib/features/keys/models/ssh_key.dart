import 'package:freezed_annotation/freezed_annotation.dart';

part 'ssh_key.freezed.dart';
part 'ssh_key.g.dart';

@freezed
abstract class SshKey with _$SshKey {
  const factory SshKey({
    required String id,
    required String label,
    required String type, // 'ed25519', 'rsa', 'ecdsa'
    required String fingerprint,
    required String publicKey,
    DateTime? createdAt,
  }) = _SshKey;

  factory SshKey.fromJson(Map<String, dynamic> json) =>
      _$SshKeyFromJson(json);
}
