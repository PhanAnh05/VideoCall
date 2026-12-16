import 'package:flutter_test/flutter_test.dart';
import 'package:video_call_flutter/services/connection_config.dart';

void main() {
  test('HTTPS, WSS and bare domains use TLS without port 8080', () {
    for (final value in [
      'https://demo.example.com/',
      'wss://demo.example.com/ws/signaling/',
      'demo.example.com',
    ]) {
      expect(
        signalingUri(value).toString(),
        'wss://demo.example.com/ws/signaling',
      );
    }
  });

  test('Explicit port and prefix are shared with the ICE route', () {
    final config = ConnectionConfig(
      'https://demo.example.com:8443/api1/',
      'pass',
    );
    expect(
      config.socket.toString(),
      'wss://demo.example.com:8443/api1/ws/signaling',
    );
    expect(
      config.iceUri.toString(),
      'https://demo.example.com:8443/api1/api/ice',
    );
    expect(config.headers['Authorization'], 'Bearer pass');
  });

  test('No code in cleartext or credentials in server address', () {
    expect(() => ConnectionConfig('10.0.2.2', 'pass'), throwsFormatException);
    expect(
      () => signalingUri('https://a:b@example.com'),
      throwsFormatException,
    );
    expect(
      () => signalingUri('https://example.com/?code=123'),
      throwsFormatException,
    );
    expect(() => signalingUri('ftp://demo.example.com'), throwsFormatException);
  });

  test('LAN uses default STUN without credentials', () async {
    final config = ConnectionConfig('10.0.2.2:8080', '');
    expect(config.headers, isEmpty);
    expect(await config.iceServers(), defaultIceServers);
  });

  test('Public Render HTTPS server maps to WSS and public ICE route', () {
    final config = ConnectionConfig('https://videocall-server.onrender.com', '');
    expect(
      config.socket.toString(),
      'wss://videocall-server.onrender.com/ws/signaling',
    );
    expect(
      config.iceUri.toString(),
      'https://videocall-server.onrender.com/api/ice',
    );
    expect(config.headers, isEmpty);
  });
}
