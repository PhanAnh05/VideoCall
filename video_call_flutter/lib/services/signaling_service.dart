import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/signal_message.dart';
import 'connection_config.dart';

/// Dịch vụ kết nối WebSocket tới Backend Java (`VideoCallServer`)
/// để đăng nhập danh sách trực tuyến và truyền tín hiệu cuộc gọi (Signaling).
class SignalingService {
  WebSocket? _socket;
  ConnectionConfig? _config;

  Future<List<Map<String, dynamic>>> iceServers() async {
    final config = _config;
    if (config == null) throw StateError('Chưa kết nối máy chủ.');
    return config.iceServers();
  }

  String? _currentUsername;
  List<String> _latestOnlineUsers = <String>[];
  Completer<void>? _pendingJoinCompleter;

  final _onlineUsersController = StreamController<List<String>>.broadcast();
  final _groupController = StreamController<SignalMessage>.broadcast();
  Stream<SignalMessage> get groupEvents => _groupController.stream;
  Set<String> _groupUsers = {};
  bool canGroupCall(String name) => _groupUsers.contains(name);
  void sendGroup(SignalMessage msg) => _send(msg);
  final _incomingCallController = StreamController<String>.broadcast();
  final _callAcceptedController = StreamController<String>.broadcast();
  final _callRejectedController =
      StreamController<({String from, String reason})>.broadcast();
  final _offerController =
      StreamController<({String from, String sdp})>.broadcast();
  final _answerController =
      StreamController<({String from, String sdp})>.broadcast();
  final _iceCandidateController =
      StreamController<
        ({String from, String? sdpMid, int sdpMLineIndex, String candidate})
      >.broadcast();
  final _callEndedController =
      StreamController<({String from, String reason})>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _disconnectedController = StreamController<String>.broadcast();

  String? get currentUsername => _currentUsername;
  List<String> get latestOnlineUsers => List.unmodifiable(_latestOnlineUsers);
  bool get isConnected =>
      _socket != null && _socket!.readyState == WebSocket.open;

  Stream<List<String>> get onlineUsersStream => _onlineUsersController.stream;
  Stream<String> get incomingCallStream => _incomingCallController.stream;
  Stream<String> get callAcceptedStream => _callAcceptedController.stream;
  Stream<({String from, String reason})> get callRejectedStream =>
      _callRejectedController.stream;
  Stream<({String from, String sdp})> get offerStream =>
      _offerController.stream;
  Stream<({String from, String sdp})> get answerStream =>
      _answerController.stream;
  Stream<({String from, String? sdpMid, int sdpMLineIndex, String candidate})>
  get iceCandidateStream => _iceCandidateController.stream;
  Stream<({String from, String reason})> get callEndedStream =>
      _callEndedController.stream;
  Stream<String> get errorStream => _errorController.stream;
  Stream<String> get disconnectedStream => _disconnectedController.stream;

  /// Chuẩn hóa địa chỉ người dùng nhập (vd: `192.168.1.5` hoặc `10.0.2.2:8080`)
  /// thành URL WebSocket đầy đủ `ws://<host:port>/ws/signaling`.
  static String buildWebSocketUrl(String input) =>
      signalingUri(input).toString();

  /// Kết nối tới Java Backend và gửi bản tin `JOIN`.
  Future<void> connectAndJoin({
    required String serverAddress,
    required String username,
    String accessCode = '',
  }) async {
    final cleanName = username.trim();
    if (cleanName.isEmpty) {
      throw Exception('Tên hiển thị không được để trống.');
    }

    await disconnect();

    final config = ConnectionConfig(serverAddress, accessCode);
    final WebSocket ws;
    try {
      ws = await WebSocket.connect(
        config.socket.toString(),
        headers: config.headers,
      ).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw Exception(
        'Không thể kết nối. Kiểm tra địa chỉ, mã truy cập và mạng.',
      );
    }

    _config = config;
    ws.pingInterval = const Duration(seconds: 20);
    _socket = ws;
    _currentUsername = cleanName;

    final joinCompleter = Completer<void>();
    _pendingJoinCompleter = joinCompleter;

    ws.listen(
      (dynamic rawData) {
        if (_socket != ws) return;
        if (rawData is String) {
          _handleRawMessage(rawData);
        }
      },
      onError: (Object error) {
        if (_socket != ws) return;
        _failPendingJoin('Lỗi kết nối WebSocket: $error');
        _socket = null;
        _disconnectedController.add('Mất kết nối với máy chủ.');
      },
      onDone: () {
        if (_socket != ws) return;
        _failPendingJoin('Máy chủ đã đóng kết nối.');
        _socket = null;
        _disconnectedController.add('Đã ngắt kết nối khỏi máy chủ.');
      },
      cancelOnError: false,
    );

    _send(
      SignalMessage(type: SignalType.join, from: cleanName, groupCapable: true),
    );

    try {
      await joinCompleter.future.timeout(const Duration(seconds: 12));
    } catch (_) {
      if (_socket == ws) await disconnect();
      rethrow;
    }
  }

  void sendCallRequest(String toUser) {
    _send(
      SignalMessage(
        type: SignalType.callRequest,
        from: _currentUsername,
        to: toUser,
      ),
    );
  }

  void sendCallAccept(String toUser) {
    _send(
      SignalMessage(
        type: SignalType.callAccept,
        from: _currentUsername,
        to: toUser,
      ),
    );
  }

  void sendCallReject(String toUser, String reason) {
    _send(
      SignalMessage(
        type: SignalType.callReject,
        from: _currentUsername,
        to: toUser,
        message: reason,
      ),
    );
  }

  void sendOffer(String toUser, String sdp) {
    _send(
      SignalMessage(
        type: SignalType.offer,
        from: _currentUsername,
        to: toUser,
        sdp: sdp,
      ),
    );
  }

  void sendAnswer(String toUser, String sdp) {
    _send(
      SignalMessage(
        type: SignalType.answer,
        from: _currentUsername,
        to: toUser,
        sdp: sdp,
      ),
    );
  }

  void sendIceCandidate(String toUser, RTCIceCandidate candidate) {
    if (candidate.candidate == null) return;
    _send(
      SignalMessage(
        type: SignalType.iceCandidate,
        from: _currentUsername,
        to: toUser,
        sdpMid: candidate.sdpMid,
        sdpMLineIndex: candidate.sdpMLineIndex ?? 0,
        candidate: candidate.candidate,
      ),
    );
  }

  void sendEndCall(String toUser) {
    _send(
      SignalMessage(
        type: SignalType.endCall,
        from: _currentUsername,
        to: toUser,
      ),
    );
  }

  Future<void> disconnect() async {
    final oldSocket = _socket;
    _config = null;
    _socket = null;
    _currentUsername = null;
    _latestOnlineUsers = <String>[];
    _groupUsers = {};
    _failPendingJoin('Đã hủy kết nối.');
    if (oldSocket != null) {
      try {
        await oldSocket.close();
      } catch (_) {}
    }
  }

  void _send(SignalMessage message) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) {
      return;
    }
    ws.add(jsonEncode(message.toJson()));
  }

  void _handleRawMessage(String rawJson) {
    final SignalMessage msg;
    try {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      msg = SignalMessage.fromJson(map);
    } catch (_) {
      return;
    }

    switch (msg.type) {
      case SignalType.joinOk:
        if (msg.from != null) {
          _currentUsername = msg.from;
        }
        final completer = _pendingJoinCompleter;
        _pendingJoinCompleter = null;
        if (completer != null && !completer.isCompleted) {
          completer.complete();
        }
        break;

      case SignalType.onlineUsers:
        _groupUsers = {...?msg.groupUsers};
        final users = List<String>.from(msg.users ?? const <String>[]);
        _latestOnlineUsers = users;
        _onlineUsersController.add(users);
        break;

      case SignalType.callRequest:
        if (msg.from != null) {
          _incomingCallController.add(msg.from!);
        }
        break;

      case SignalType.callAccept:
        if (msg.from != null) {
          _callAcceptedController.add(msg.from!);
        }
        break;

      case SignalType.callReject:
        _callRejectedController.add((
          from: msg.from ?? '',
          reason: msg.message ?? 'Đối phương đã từ chối cuộc gọi.',
        ));
        break;

      case SignalType.offer:
        if (msg.from != null && msg.sdp != null) {
          _offerController.add((from: msg.from!, sdp: msg.sdp!));
        }
        break;

      case SignalType.answer:
        if (msg.from != null && msg.sdp != null) {
          _answerController.add((from: msg.from!, sdp: msg.sdp!));
        }
        break;

      case SignalType.iceCandidate:
        if (msg.from != null && msg.candidate != null) {
          _iceCandidateController.add((
            from: msg.from!,
            sdpMid: msg.sdpMid,
            sdpMLineIndex: msg.sdpMLineIndex ?? 0,
            candidate: msg.candidate!,
          ));
        }
        break;

      case SignalType.endCall:
        _callEndedController.add((
          from: msg.from ?? '',
          reason: msg.message ?? 'Cuộc gọi đã kết thúc.',
        ));
        break;

      case SignalType.error:
        final errText = msg.message ?? 'Có lỗi từ máy chủ.';
        _failPendingJoin(errText);
        _errorController.add(errText);
        break;

      case SignalType.join:
        break;
      case SignalType.groupCreate:
      case SignalType.groupInvite:
      case SignalType.groupAccept:
      case SignalType.groupLeave:
      case SignalType.groupState:
      case SignalType.groupEnd:
      case SignalType.groupOffer:
      case SignalType.groupAnswer:
      case SignalType.groupIce:
      case SignalType.groupRetry:
        if (msg.groupId != null) _groupController.add(msg);
        break;
    }
  }

  void _failPendingJoin(String reason) {
    final completer = _pendingJoinCompleter;
    _pendingJoinCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(Exception(reason));
    }
  }
}
