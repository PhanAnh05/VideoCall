import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/signal_message.dart';
import 'webrtc_service.dart';

/// One connection per pair. Only the earlier member sends offers and starts
/// the fallback, so simultaneous joins cannot produce competing offers.
class GroupLink {
  final String name;
  final String groupId;
  final bool offers;
  final List<Map<String, dynamic>> servers;
  final MediaStream local;
  final void Function(SignalMessage) send;
  final void Function() changed;
  GroupLink({
    required this.name,
    required this.groupId,
    required this.offers,
    required this.servers,
    required this.local,
    required this.send,
    required this.changed,
  });

  WebRtcService rtc = WebRtcService();
  Future<void> _queue = Future.value();
  Timer? _deadline;
  bool _closed = false;
  bool _failed = false;
  int _attempt = 0;
  bool get hasTurn => servers.any((s) => s['credential'] != null);
  bool get connected => rtc.isConnected;
  String get status {
    if (connected) return rtc.remoteVideoReady ? '' : 'Chỉ âm thanh';
    if (_failed) return hasTurn ? 'Lỗi kết nối' : 'Không có TURN';
    return _attempt == 0 ? 'Đang kết nối…' : 'Đang thử TURN…';
  }

  void _enqueue(Future<void> Function() action) {
    _queue = _queue.then((_) async {
      if (_closed) return;
      try {
        await action();
      } catch (_) {
        if (!_closed) _onTimeout();
      }
    });
  }

  void start() => _enqueue(_initialize);

  void _signal(SignalType type, {String? sdp, RTCIceCandidate? ice}) {
    if (_closed) return;
    send(
      SignalMessage(
        type: type,
        groupId: groupId,
        to: name,
        attempt: _attempt,
        sdp: sdp,
        candidate: ice?.candidate,
        sdpMid: ice?.sdpMid,
        sdpMLineIndex: ice?.sdpMLineIndex ?? 0,
      ),
    );
  }

  Future<void> _initialize() async {
    _failed = false;
    final current = rtc;
    current.addListener(_update);
    _armTimer();
    await current.init(
      shared: local,
      iceServers: _attempt == 0
          ? servers.where((s) => s['credential'] == null).toList()
          : servers,
      onOfferCreated: (sdp) => _signal(SignalType.groupOffer, sdp: sdp),
      onAnswerCreated: (sdp) => _signal(SignalType.groupAnswer, sdp: sdp),
      onIceCandidate: (ice) => _signal(SignalType.groupIce, ice: ice),
    );
    if (!_closed && offers) await current.createOffer();
  }

  void _armTimer() {
    _deadline?.cancel();
    final seconds = _attempt == 0 && hasTurn && offers ? 12 : 40;
    _deadline = Timer(Duration(seconds: seconds), _onTimeout);
  }

  void _update() {
    if (_closed) return;
    if (connected) {
      _failed = false;
      _deadline?.cancel();
      _deadline = null;
    } else if (rtc.failed) {
      _onTimeout();
    } else if (_deadline == null && !_failed) {
      _armTimer();
    }
    changed();
  }

  void _onTimeout() {
    if (_closed || connected || _failed) return;
    _failed = true;
    if (_attempt == 0 && hasTurn && offers) {
      _enqueue(() async {
        if (!connected && _attempt == 0) await _retry();
      });
    }
    changed();
  }

  Future<void> _retry() async {
    _deadline?.cancel();
    final old = rtc;
    old.removeListener(_update);
    _attempt = 1;
    rtc = WebRtcService();
    _failed = false;
    if (offers) _signal(SignalType.groupRetry);
    changed();
    await old.disposeCall();
    if (!_closed) await _initialize();
  }

  void receive(SignalMessage msg) {
    _enqueue(() async {
      if (msg.type == SignalType.groupRetry &&
          msg.attempt == 1 &&
          _attempt == 0 &&
          !offers) {
        await _retry();
        return;
      }
      if (msg.attempt != _attempt) return;
      switch (msg.type) {
        case SignalType.groupOffer:
          if (!offers && msg.sdp != null) await rtc.handleRemoteOffer(msg.sdp!);
        case SignalType.groupAnswer:
          if (offers && msg.sdp != null) await rtc.handleRemoteAnswer(msg.sdp!);
        case SignalType.groupIce:
          if (msg.candidate == null) return;
          try {
            await rtc.addRemoteIceCandidate(
              candidate: msg.candidate!,
              sdpMid: msg.sdpMid,
              sdpMLineIndex: msg.sdpMLineIndex ?? 0,
            );
          } catch (_) {
            // One unusable candidate should not discard the other routes.
          }
        default:
          break;
      }
    });
  }

  Future<void> close() async {
    _closed = true;
    _deadline?.cancel();
    rtc.removeListener(_update);
    await rtc.disposeCall();
  }
}
