import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';

import 'app.dart';
import 'core/services/notification_service.dart';

/// iOS 14+ requires user permission for local-network access. Dart's POSIX
/// `Socket.connect()` does NOT trigger the system permission prompt — it
/// silently fails with EHOSTUNREACH until the user grants access. We try a
/// few tricks to force iOS to evaluate the permission and surface the dialog.
Future<void> _triggerLocalNetworkPermission() async {
  if (!Platform.isIOS) return;

  // Diagnostic 1: enumerate network interfaces.
  // If iOS has denied local-network access, this call returns ONLY loopback
  // (or just cellular). Seeing en0 with a 192.168.x.x address means iOS is
  // exposing the WiFi interface to us, i.e. permission is effectively granted.
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: true,
      includeLinkLocal: true,
    );
    // ignore: avoid_print
    print('[LocalNetwork] NetworkInterface.list() returned '
        '${interfaces.length} interfaces:');
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        // ignore: avoid_print
        print('  - ${iface.name}: ${addr.address} (${addr.type.name})');
      }
    }
  } catch (e) {
    // ignore: avoid_print
    print('[LocalNetwork] NetworkInterface.list() failed: $e');
  }

  // Diagnostic 2: resolve a .local hostname — forces iOS mDNSResponder to
  // run, which goes through the local-network permission gate and is a
  // documented way to trigger the permission dialog.
  try {
    // ignore: avoid_print
    print('[LocalNetwork] looking up _services._dns-sd._udp.local ...');
    final results = await InternetAddress.lookup(
      '_services._dns-sd._udp.local',
    ).timeout(const Duration(seconds: 2), onTimeout: () => const []);
    // ignore: avoid_print
    print('[LocalNetwork] mDNS lookup returned ${results.length} results');
  } catch (e) {
    // ignore: avoid_print
    print('[LocalNetwork] mDNS lookup failed: $e');
  }

  // Diagnostic 3: try SSDP multicast as a fallback trigger.
  try {
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
      reuseAddress: true,
    );
    socket.broadcastEnabled = true;
    const message =
        'M-SEARCH * HTTP/1.1\r\n'
        'HOST: 239.255.255.250:1900\r\n'
        'MAN: "ssdp:discover"\r\n'
        'MX: 1\r\n'
        'ST: ssdp:all\r\n'
        '\r\n';
    final sent = socket.send(
      utf8.encode(message),
      InternetAddress('239.255.255.250'),
      1900,
    );
    // ignore: avoid_print
    print('[LocalNetwork] SSDP sent=$sent bytes');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    socket.close();
  } catch (e) {
    // ignore: avoid_print
    print('[LocalNetwork] SSDP trigger failed: $e');
  }

  // ignore: avoid_print
  print('[LocalNetwork] trigger done');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await _triggerLocalNetworkPermission();

  await NotificationService.instance.init();

  // Register pure-Dart VT emulator as the platform implementation.
  // This bypasses the native Ghostty FFI which isn't compiled yet.
  GhosttyPlatform.instance = DartTerminalEmulator();

  runApp(
    const ProviderScope(
      child: TerminalHimeApp(),
    ),
  );
}
