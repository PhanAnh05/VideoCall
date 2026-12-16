import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Quản lý luồng Camera, Micro và kết nối WebRTC P2P giữa 2 thiết bị.
class WebRtcService extends ChangeNotifier {
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  final List<RTCIceCandidate> _pendingCandidates = <RTCIceCandidate>[];

  bool _remoteDescriptionSet = false;
  bool _disposed = false;
  bool _micEnabled = true;
  bool _camEnabled = true;
  bool _speakerOn = true;
  bool _remoteVideoReady = false;
  bool _isConnected = false;
  bool _failed = false;
  bool _isFrontCamera = true;
  bool _iceDisconnected = false;
  bool get failed => _failed;
  bool get isFrontCamera => _isFrontCamera;
  bool get iceDisconnected => _iceDisconnected;

  bool get micEnabled => _micEnabled;
  bool get camEnabled => _camEnabled;
  bool get speakerOn => _speakerOn;
  bool get remoteVideoReady => _remoteVideoReady;
  bool get isConnected => _isConnected;

  // Only the owner acquires and releases the device. Each group link borrows it.
  MediaStream get sharedStream => _localStream!;
  Future<void> openGroupMedia() async {
    await localRenderer.initialize();
    if (!_disposed) await _startLocalMedia(group: true);
  }

  Future<void> init({
    MediaStream? shared,
    required List<Map<String, dynamic>> iceServers,
    required void Function(String sdp) onOfferCreated,
    required void Function(String sdp) onAnswerCreated,
    required void Function(RTCIceCandidate candidate) onIceCandidate,
  }) async {
    if (shared == null) await localRenderer.initialize();
    if (_disposed) return;
    await remoteRenderer.initialize();
    if (_disposed) return;

    if (shared == null) await _startLocalMedia();
    if (_disposed) return;

    final config = <String, dynamic>{
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
      if (shared != null) 'bundlePolicy': 'max-bundle',
    };

    final pc = await createPeerConnection(config);
    if (_disposed) {
      await pc.close();
      await pc.dispose();
      return;
    }
    _peerConnection = pc;

    final stream = shared ?? _localStream!;
    for (final track in stream.getTracks()) {
      if (_disposed) return;
      await pc.addTrack(track, stream);
    }

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (_disposed || candidate.candidate == null) return;
      onIceCandidate(candidate);
    };

    pc.onTrack = (RTCTrackEvent event) async {
      if (_disposed) return;
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        remoteRenderer.srcObject = _remoteStream;
      } else {
        _remoteStream ??= await createLocalMediaStream('remote');
        await _remoteStream!.addTrack(event.track);
        remoteRenderer.srcObject = _remoteStream;
      }
      if (event.track.kind == 'video') _remoteVideoReady = true;
      _safeNotify();
    };

    pc.onIceConnectionState = (RTCIceConnectionState state) {
      if (_disposed) return;
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _isConnected = true;
        _failed = false;
        _iceDisconnected = false;
        _safeNotify();
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
        _isConnected = false;
        _failed = false;
        _iceDisconnected = true;
        _safeNotify();
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _isConnected = false;
        _failed = true;
        _iceDisconnected = false;
        _safeNotify();
      }
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (_disposed) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _isConnected = true;
        _failed = false;
        _iceDisconnected = false;
        _safeNotify();
      }
    };

    _onOfferCreated = onOfferCreated;
    _onAnswerCreated = onAnswerCreated;
  }

  void Function(String sdp)? _onOfferCreated;
  void Function(String sdp)? _onAnswerCreated;

  Future<void> _startLocalMedia({bool group = false}) async {
    final constraints = <String, dynamic>{
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': {
        'facingMode': 'user',
        'width': {'ideal': group ? 480 : 640},
        'height': {'ideal': group ? 360 : 480},
        'frameRate': {'ideal': group ? 15 : 30},
      },
    };

    try {
      _localStream = await navigator.mediaDevices.getUserMedia(constraints);
    } catch (_) {
      // Dự phòng nếu thiết bị không có camera vẫn giữ được âm thanh
      _camEnabled = false;
      try {
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': false,
        });
      } catch (_) {
        throw StateError('Không thể mở micro.');
      }
    }

    if (_disposed) {
      for (final track in _localStream!.getTracks()) {
        await track.stop();
      }
      await _localStream!.dispose();
      _localStream = null;
      return;
    }
    if (_localStream != null) {
      localRenderer.srcObject = _localStream;
    }

    if (!kIsWeb) {
      try {
        await Helper.setSpeakerphoneOn(_speakerOn);
      } catch (_) {}
    }
    _safeNotify();
  }

  Future<void> createOffer() async {
    final pc = _peerConnection;
    if (_disposed || pc == null) return;

    final offer = await pc.createOffer({
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': true,
    });
    await pc.setLocalDescription(offer);
    if (!_disposed && offer.sdp != null) {
      _onOfferCreated?.call(offer.sdp!);
    }
  }

  Future<void> handleRemoteOffer(String sdp) async {
    final pc = _peerConnection;
    if (_disposed || pc == null) return;

    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    _remoteDescriptionSet = true;
    await _flushPendingCandidates();

    final answer = await pc.createAnswer({
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': true,
    });
    await pc.setLocalDescription(answer);
    if (!_disposed && answer.sdp != null) {
      _onAnswerCreated?.call(answer.sdp!);
    }
  }

  Future<void> handleRemoteAnswer(String sdp) async {
    final pc = _peerConnection;
    if (_disposed || pc == null) return;

    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
    _remoteDescriptionSet = true;
    await _flushPendingCandidates();
  }

  Future<void> addRemoteIceCandidate({
    required String candidate,
    String? sdpMid,
    required int sdpMLineIndex,
  }) async {
    final ice = RTCIceCandidate(candidate, sdpMid, sdpMLineIndex);
    final pc = _peerConnection;
    if (_disposed) return;
    if (pc == null || !_remoteDescriptionSet) {
      _pendingCandidates.add(ice);
      return;
    }
    await pc.addCandidate(ice);
  }

  Future<void> _flushPendingCandidates() async {
    final pc = _peerConnection;
    if (pc == null) return;
    for (final c in _pendingCandidates) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
    _pendingCandidates.clear();
  }

  void toggleMic() {
    _micEnabled = !_micEnabled;
    for (final track
        in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = _micEnabled;
    }
    _safeNotify();
  }

  void toggleCamera() {
    _camEnabled = !_camEnabled;
    for (final track
        in _localStream?.getVideoTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = _camEnabled;
    }
    _safeNotify();
  }

  Future<void> switchCamera() async {
    final videoTracks =
        _localStream?.getVideoTracks() ?? const <MediaStreamTrack>[];
    if (videoTracks.isEmpty) return;
    try {
      final isFront = await Helper.switchCamera(videoTracks.first);
      _isFrontCamera = isFront;
      _safeNotify();
    } catch (_) {}
  }

  Future<void> toggleSpeaker() async {
    _speakerOn = !_speakerOn;
    if (!kIsWeb) {
      try {
        await Helper.setSpeakerphoneOn(_speakerOn);
      } catch (_) {}
    }
    _safeNotify();
  }

  Future<void> disposeCall() async {
    if (_disposed) return;
    _disposed = true;
    _pendingCandidates.clear();

    try {
      for (final track
          in _localStream?.getTracks() ?? const <MediaStreamTrack>[]) {
        await track.stop();
      }
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;

    try {
      await _remoteStream?.dispose();
    } catch (_) {}
    _remoteStream = null;

    try {
      await _peerConnection?.close();
      await _peerConnection?.dispose();
    } catch (_) {}
    _peerConnection = null;

    try {
      if (localRenderer.textureId != null) {
        localRenderer.srcObject = null;
        await localRenderer.dispose();
      }
    } catch (_) {}
    try {
      if (remoteRenderer.textureId != null) {
        remoteRenderer.srcObject = null;
        await remoteRenderer.dispose();
      }
    } catch (_) {}
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}
