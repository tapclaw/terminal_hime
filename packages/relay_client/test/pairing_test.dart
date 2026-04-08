import 'dart:convert';
import 'package:relay_client/src/types.dart';
import 'package:test/test.dart';

void main() {
  test('QrData parses valid JSON', () {
    final qr = QrData.fromJson(jsonEncode({
      'v': 1,
      'relay': 'ws://localhost:9877',
      'sessionId': 'abc',
      'pairToken': 'tok',
      'daemonPk': 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
    }));
    expect(qr.v, 1);
    expect(qr.relay, 'ws://localhost:9877');
    expect(qr.sessionId, 'abc');
  });

  test('QrData rejects invalid JSON', () {
    expect(() => QrData.fromJson('not json'), throwsA(anything));
  });
}
