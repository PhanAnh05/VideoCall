import 'package:flutter_test/flutter_test.dart';
import 'package:video_call_flutter/models/signal_message.dart';
import 'package:video_call_flutter/services/signaling_service.dart';

void main() {
  group('SignalMessage', () {
    test('toJson va fromJson cho JOIN va ONLINE_USERS', () {
      const join = SignalMessage(type: SignalType.join, from: 'SinhVien1');
      final joinJson = join.toJson();
      expect(joinJson, {'type': 'JOIN', 'from': 'SinhVien1'});

      final parsedOnline = SignalMessage.fromJson({
        'type': 'ONLINE_USERS',
        'users': ['SinhVien1', 'SinhVien2'],
      });
      expect(parsedOnline.type, SignalType.onlineUsers);
      expect(parsedOnline.users, ['SinhVien1', 'SinhVien2']);
    });

    test('toJson va fromJson cho OFFER va ICE_CANDIDATE', () {
      const offer = SignalMessage(
        type: SignalType.offer,
        from: 'May1',
        to: 'May2',
        sdp: 'v=0-offer',
      );
      final parsedOffer = SignalMessage.fromJson(offer.toJson());
      expect(parsedOffer.type, SignalType.offer);
      expect(parsedOffer.from, 'May1');
      expect(parsedOffer.to, 'May2');
      expect(parsedOffer.sdp, 'v=0-offer');

      final parsedIce = SignalMessage.fromJson({
        'type': 'ICE_CANDIDATE',
        'from': 'May1',
        'to': 'May2',
        'sdpMid': '0',
        'sdpMLineIndex': 0,
        'candidate': 'candidate:1 1 UDP 1234 192.168.1.5 50000 typ host',
      });
      expect(parsedIce.type, SignalType.iceCandidate);
      expect(parsedIce.sdpMid, '0');
      expect(parsedIce.sdpMLineIndex, 0);
      expect(parsedIce.candidate, contains('192.168.1.5'));
    });
  });

  group('SignalingService.buildWebSocketUrl', () {
    test('chuan hoa IP LAN va dia chi mac dinh', () {
      expect(
        SignalingService.buildWebSocketUrl('192.168.1.15'),
        'ws://192.168.1.15:8080/ws/signaling',
      );
      expect(
        SignalingService.buildWebSocketUrl('10.0.2.2:8080'),
        'ws://10.0.2.2:8080/ws/signaling',
      );
      expect(
        SignalingService.buildWebSocketUrl('http://192.168.1.15:8080/'),
        'ws://192.168.1.15:8080/ws/signaling',
      );
      expect(
        SignalingService.buildWebSocketUrl(''),
        'ws://10.0.2.2:8080/ws/signaling',
      );
    });
  });
}
