import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import '../widgets/call_control_bar.dart';

/// Màn hình 3: Hiển thị video gọi trực tiếp WebRTC P2P và thanh điều khiển cuộc gọi.
class VideoCallScreen extends StatefulWidget {
  final SignalingService signalingService;
  final String peerName;
  final bool isCaller;

  const VideoCallScreen({
    super.key,
    required this.signalingService,
    required this.peerName,
    required this.isCaller,
  });

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  final WebRtcService _webRtcService = WebRtcService();
  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];

  Timer? _durationTimer;
  Timer? _deadline;
  bool _hasTurn = false;
  bool _requested = false;
  int _elapsedSeconds = 0;
  late String _statusText;
  bool _callClosed = false;

  @override
  void initState() {
    super.initState();
    _statusText = 'Đang chuẩn bị...';
    _webRtcService.addListener(_onWebRtcChanged);
    _bindSignalingStreams();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      await _initializeCall().timeout(const Duration(seconds: 30));
    } catch (_) {
      _closeCall(
        notifyPeer: true,
        toastMessage: 'Không thể chuẩn bị cuộc gọi. Kiểm tra máy chủ, TURN và quyền camera, micro.',
      );
    }
  }

  Future<void> _initializeCall() async {
    final servers = await widget.signalingService.iceServers();
    if (_callClosed || !mounted) return;
    _hasTurn = servers.any((s) => s['credential'] != null);
    await _webRtcService.init(
      iceServers: servers,
      onOfferCreated: (sdp) {
        if (!_callClosed) {
          widget.signalingService.sendOffer(widget.peerName, sdp);
        }
      },
      onAnswerCreated: (sdp) {
        if (!_callClosed) {
          widget.signalingService.sendAnswer(widget.peerName, sdp);
        }
      },
      onIceCandidate: (candidate) {
        if (!_callClosed) {
          widget.signalingService.sendIceCandidate(widget.peerName, candidate);
        }
      },
    );

    if (_callClosed || !mounted) return;

    // Chỉ mời hoặc chấp nhận khi cả camera và PeerConnection đã sẵn sàng.
    if (widget.isCaller) {
      setState(() => _statusText = 'Đang đổ chuông...');
      _requested = true;
      widget.signalingService.sendCallRequest(widget.peerName);
      _deadline = Timer(const Duration(seconds: 60), () {
        _closeCall(notifyPeer: true, toastMessage: 'Đối phương chưa trả lời.');
      });
    } else {
      _waitForMedia();
      widget.signalingService.sendCallAccept(widget.peerName);
    }
  }

  void _waitForMedia() {
    _deadline?.cancel();
    setState(() => _statusText = 'Đang kết nối...');
    _deadline = Timer(const Duration(seconds: 40), _connectionFailed);
  }

  void _connectionFailed() {
    _closeCall(
      notifyPeer: true,
      toastMessage: _hasTurn
          ? 'Không kết nối được cuộc gọi. Hãy kiểm tra mạng và máy chủ TURN.'
          : 'Kết nối trực tiếp thất bại. Thử mạng khác hoặc cấu hình TURN trên máy chủ.',
    );
  }

  void _bindSignalingStreams() {
    _subs.add(
      widget.signalingService.callAcceptedStream.listen((fromUser) {
        if (_callClosed || fromUser != widget.peerName) return;
        if (widget.isCaller) {
          _waitForMedia();
          _webRtcService.createOffer().catchError((_) => _connectionFailed());
        }
      }),
    );

    _subs.add(
      widget.signalingService.callRejectedStream.listen((event) {
        if (_callClosed || event.from != widget.peerName) return;
        _closeCall(notifyPeer: false, toastMessage: event.reason);
      }),
    );

    _subs.add(
      widget.signalingService.offerStream.listen((event) {
        if (_callClosed || event.from != widget.peerName) return;
        _webRtcService
            .handleRemoteOffer(event.sdp)
            .catchError((_) => _connectionFailed());
      }),
    );

    _subs.add(
      widget.signalingService.answerStream.listen((event) {
        if (_callClosed || event.from != widget.peerName) return;
        _webRtcService
            .handleRemoteAnswer(event.sdp)
            .catchError((_) => _connectionFailed());
      }),
    );

    _subs.add(
      widget.signalingService.iceCandidateStream.listen((event) {
        if (_callClosed || event.from != widget.peerName) return;
        _webRtcService
            .addRemoteIceCandidate(
              candidate: event.candidate,
              sdpMid: event.sdpMid,
              sdpMLineIndex: event.sdpMLineIndex,
            )
            .catchError((_) {});
      }),
    );

    _subs.add(
      widget.signalingService.callEndedStream.listen((event) {
        if (_callClosed || event.from != widget.peerName) return;
        _closeCall(notifyPeer: false, toastMessage: event.reason);
      }),
    );

    _subs.add(
      widget.signalingService.errorStream.listen((errText) {
        if (_callClosed) return;
        _closeCall(notifyPeer: false, toastMessage: errText);
      }),
    );

    _subs.add(
      widget.signalingService.disconnectedStream.listen((reason) {
        if (_callClosed) return;
        _closeCall(notifyPeer: false, toastMessage: reason);
      }),
    );
  }

  void _onWebRtcChanged() {
    if (!mounted || _callClosed) return;
    if (_webRtcService.failed) return _connectionFailed();
    if (_webRtcService.isConnected && _durationTimer == null) {
      _deadline?.cancel();
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _callClosed) return;
        if (!_webRtcService.isConnected) return;
        setState(() {
          _elapsedSeconds++;
          _statusText = 'Đang gọi • ${_formatDuration(_elapsedSeconds)}';
        });
      });
      setState(() {
        _statusText = 'Đang gọi • 00:00';
      });
    } else if (_webRtcService.iceDisconnected && _durationTimer != null) {
      setState(() {
        _statusText = 'Đang kết nối lại...';
      });
    } else if (_webRtcService.isConnected && _durationTimer != null) {
      setState(() {
        _statusText = 'Đang gọi • ${_formatDuration(_elapsedSeconds)}';
      });
    } else {
      setState(() {});
    }
  }

  String _formatDuration(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _closeCall({required bool notifyPeer, String? toastMessage}) {
    if (_callClosed) return;
    _callClosed = true;
    _deadline?.cancel();
    _durationTimer?.cancel();

    if (notifyPeer && (!widget.isCaller || _requested)) {
      widget.signalingService.sendEndCall(widget.peerName);
    }

    if (!mounted) return;
    if (toastMessage != null && toastMessage.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(toastMessage)));
    }
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _callClosed = true;
    _deadline?.cancel();
    _durationTimer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _webRtcService.removeListener(_onWebRtcChanged);
    _webRtcService.disposeCall();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _closeCall(notifyPeer: true);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B1120),
        body: SafeArea(
          child: Stack(
            children: [
              // Video đối phương toàn màn hình
              Positioned.fill(
                child: _webRtcService.remoteVideoReady
                    ? RTCVideoView(
                        _webRtcService.remoteRenderer,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      )
                    : Container(
                        color: const Color(0xFF0F172A),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 48,
                              backgroundColor: const Color(0xFF2563EB),
                              child: Text(
                                widget.peerName[0].toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 38,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              widget.peerName,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _statusText,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),

              // Video bản thân thu nhỏ góc trên phải
              Positioned(
                top: 16,
                right: 16,
                width: 112,
                height: 156,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    color: const Color(0xFF1E293B),
                    child: _webRtcService.camEnabled
                        ? RTCVideoView(
                            _webRtcService.localRenderer,
                            mirror: _webRtcService.isFrontCamera,
                            objectFit:
                                RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                          )
                        : const Center(
                            child: Icon(
                              Icons.videocam_off_rounded,
                              color: Color(0xFF94A3B8),
                              size: 32,
                            ),
                          ),
                  ),
                ),
              ),

              // Thẻ trạng thái ở góc trên trái
              Positioned(
                top: 16,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x990F172A),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.peerName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _statusText,
                        style: const TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Thanh điều khiển cuộc gọi ở đáy
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: CallControlBar(
                  micEnabled: _webRtcService.micEnabled,
                  camEnabled: _webRtcService.camEnabled,
                  speakerOn: _webRtcService.speakerOn,
                  onToggleMic: _webRtcService.toggleMic,
                  onToggleCam: _webRtcService.toggleCamera,
                  onSwitchCamera: _webRtcService.switchCamera,
                  onToggleSpeaker: _webRtcService.toggleSpeaker,
                  onEndCall: () => _closeCall(notifyPeer: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
