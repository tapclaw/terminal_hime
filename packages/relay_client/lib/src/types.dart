import 'dart:convert';

class SessionEnvelope {
  const SessionEnvelope({
    required this.type,
    required this.sessionId,
    required this.id,
    required this.time,
    required this.role,
    required this.event,
  });
  final String type;
  final String sessionId;
  final String id;
  final int time;
  final String role;
  final Map<String, dynamic> event;

  String get eventType => event['type'] as String? ?? '';

  factory SessionEnvelope.fromJson(Map<String, dynamic> json) => SessionEnvelope(
        type: json['type'] as String? ?? 'session_message',
        sessionId: json['sessionId'] as String? ?? '',
        id: json['id'] as String? ?? '',
        time: json['time'] as int? ?? 0,
        role: json['role'] as String? ?? 'system',
        event: json['event'] as Map<String, dynamic>? ?? {},
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        'sessionId': sessionId,
        'id': id,
        'time': time,
        'role': role,
        'event': event,
      };
}

class RelayEnvelope {
  const RelayEnvelope({
    required this.v,
    required this.type,
    required this.from,
    required this.seq,
    required this.nonce,
    required this.ct,
  });
  final int v;
  final String type;
  final String from;
  final int seq;
  final String nonce;
  final String ct;

  factory RelayEnvelope.fromJson(Map<String, dynamic> json) => RelayEnvelope(
        v: json['v'] as int? ?? 1,
        type: json['type'] as String? ?? 'data',
        from: json['from'] as String? ?? 'daemon',
        seq: json['seq'] as int? ?? 0,
        nonce: json['nonce'] as String? ?? '',
        ct: json['ct'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'v': v,
        'type': type,
        'from': from,
        'seq': seq,
        'nonce': nonce,
        'ct': ct,
      };
}

class QrData {
  const QrData({
    required this.v,
    required this.relay,
    required this.sessionId,
    required this.pairToken,
    required this.daemonPk,
  });
  final int v;
  final String relay;
  final String sessionId;
  final String pairToken;
  final String daemonPk;

  factory QrData.fromJson(String jsonStr) {
    final json = Map<String, dynamic>.from(
      const JsonDecoder().convert(jsonStr) as Map,
    );
    return QrData(
      v: json['v'] as int,
      relay: json['relay'] as String,
      sessionId: json['sessionId'] as String,
      pairToken: json['pairToken'] as String,
      daemonPk: json['daemonPk'] as String,
    );
  }
}
