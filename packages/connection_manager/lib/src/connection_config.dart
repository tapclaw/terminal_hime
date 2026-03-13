enum ConnectionProtocol { ssh, mosh }

enum AuthMethod { password, publicKey, keyboardInteractive }

class ConnectionConfig {
  const ConnectionConfig({
    required this.host,
    required this.username,
    this.port = 22,
    this.protocol = ConnectionProtocol.ssh,
    this.authMethod = AuthMethod.publicKey,
    this.password,
    this.privateKey,
    this.passphrase,
    this.environment,
  });

  final String host;
  final int port;
  final String username;
  final ConnectionProtocol protocol;
  final AuthMethod authMethod;

  /// Password for password auth.
  final String? password;

  /// PEM-encoded private key for public key auth.
  final String? privateKey;

  /// Passphrase for encrypted private keys.
  final String? passphrase;

  /// Additional environment variables to set on the remote session.
  final Map<String, String>? environment;
}
