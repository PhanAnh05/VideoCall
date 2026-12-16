import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/signal_message.dart';
import '../services/group_link.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import '../widgets/call_control_bar.dart';

class GroupCallScreen extends StatefulWidget {
  const GroupCallScreen({
    super.key,
    required this.service,
    required this.groupId,
    this.invitees,
  });
  final SignalingService service;
  final String groupId;
  final List<String>? invitees;

  @override
  State<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends State<GroupCallScreen> {
  final _media = WebRtcService();
  final _links = <String, GroupLink>{};
  List<String> _pending = [];
  late final StreamSubscription<SignalMessage> _subscription;
  late final List<Map<String, dynamic>> _servers;
  late final String _me;
  Timer? _timer;
  Timer? _callTimer;
  int _elapsedSeconds = 0;
  bool _closed = false;
  bool _ready = false;
  bool _inRoom = false;

  @override
  void initState() {
    super.initState();
    _me = widget.service.currentUsername!;
    _media.addListener(_refresh);
    _subscription = widget.service.groupEvents.listen(_onSignal);
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      _servers = await widget.service.iceServers();
      if (_closed) return;
      await _media.openGroupMedia().timeout(const Duration(seconds: 25));
      if (_closed) return;
      setState(() => _ready = true);
      widget.service.sendGroup(
        SignalMessage(
          type: widget.invitees == null
              ? SignalType.groupAccept
              : SignalType.groupCreate,
          groupId: widget.groupId,
          users: widget.invitees,
        ),
      );
      _timer = Timer(
        const Duration(seconds: 12),
        () => _finish(reason: 'Máy chủ chưa xác nhận cuộc gọi nhóm.'),
      );
    } catch (_) {
      _finish(reason: 'Không thể mở cuộc gọi. Kiểm tra mạng, camera và micro.');
    }
  }

  void _refresh() {
    if (!mounted || _closed) return;
    if (_callTimer == null && _links.values.any((e) => e.connected)) {
      _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _closed) return;
        setState(() => _elapsedSeconds++);
      });
    }
    setState(() {});
  }

  String _formatDuration(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _onSignal(SignalMessage msg) {
    if (_closed || msg.groupId != widget.groupId) return;
    if (msg.type == SignalType.groupEnd) {
      _finish(notify: false, reason: msg.message);
      return;
    }
    if (msg.type != SignalType.groupState) {
      _links[msg.from]?.receive(msg);
      return;
    }
    final members = msg.users ?? [];
    if (!_ready || !members.contains(_me)) return;
    _timer?.cancel();
    _inRoom = true;
    _pending = msg.pending ?? [];
    for (final name in _links.keys.toList()) {
      if (!members.contains(name)) unawaited(_links.remove(name)!.close());
    }
    for (final name in members) {
      if (name == _me || _links.containsKey(name)) continue;
      final link = GroupLink(
        groupId: widget.groupId,
        name: name,
        local: _media.sharedStream,
        offers: members.indexOf(_me) < members.indexOf(name),
        servers: _servers,
        send: widget.service.sendGroup,
        changed: _refresh,
      );
      _links[name] = link;
      link.start();
    }
    _refresh();
  }

  void _finish({bool notify = true, String? reason}) {
    if (_closed || !mounted) return;
    _closed = true;
    _timer?.cancel();
    _callTimer?.cancel();
    if (notify) {
      widget.service.sendGroup(
        SignalMessage(type: SignalType.groupLeave, groupId: widget.groupId),
      );
    }
    if (reason != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(reason)));
    }
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _callTimer?.cancel();
    _subscription.cancel();
    _media.removeListener(_refresh);
    unawaited(_release());
    super.dispose();
  }

  Future<void> _release() async {
    await Future.wait(_links.values.map((link) => link.close()));
    await _media.disposeCall();
  }

  Widget _tile(
    String name,
    String status,
    RTCVideoRenderer? renderer, {
    bool me = false,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: ColoredBox(
            color: const Color(0xff1e293b),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (renderer != null)
                  RTCVideoView(
                    renderer,
                    key: ObjectKey(renderer),
                    mirror: me && _media.isFrontCamera,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                else
                  Center(
                    child: FractionallySizedBox(
                      widthFactor: .45,
                      heightFactor: .45,
                      child: FittedBox(
                        child: CircleAvatar(
                          backgroundColor: const Color(0xff2563eb),
                          child: Text(
                            name.characters.first.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  bottom: 10,
                  left: 10,
                  right: 10,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: const Color(0xb3121723),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            me ? 'Bạn' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (status.isNotEmpty)
                            Text(
                              status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xfffde68a),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tiles = [
      for (final link in _links.values)
        _tile(
          link.name,
          link.status,
          link.connected && link.rtc.remoteVideoReady
              ? link.rtc.remoteRenderer
              : null,
        ),
      for (final name in _pending) _tile(name, 'Đang mời…', null),
      _tile(
        _me,
        _media.micEnabled ? '' : 'Đã tắt mic',
        _ready && _media.camEnabled ? _media.localRenderer : null,
        me: true,
      ),
    ];
    final durationSuffix =
        _callTimer != null ? '  ·  ${_formatDuration(_elapsedSeconds)}' : '';
    final subtitle = !_inRoom
        ? 'Đang chuẩn bị…'
        : '${_links.length + 1} đã tham gia  ·  ${_links.values.where((e) => e.connected).length}/${_links.length} kết nối$durationSuffix';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _finish();
      },
      child: Scaffold(
        backgroundColor: const Color(0xff0b1120),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.groups_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Cuộc gọi nhóm',
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xffcbd5e1),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final split =
                          tiles.length > 2 ||
                          (tiles.length == 2 && box.maxHeight > box.maxWidth);
                      final first = tiles.length > 2 ? 2 : 1;
                      return Column(
                        children: [
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: split
                                  ? tiles.take(first).toList()
                                  : tiles,
                            ),
                          ),
                          if (split)
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: tiles.skip(first).toList(),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: CallControlBar(
                      micEnabled: _media.micEnabled,
                      camEnabled: _media.camEnabled,
                      speakerOn: _media.speakerOn,
                      onToggleMic: () {
                        if (_ready) _media.toggleMic();
                      },
                      onToggleCam: () {
                        if (_ready) _media.toggleCamera();
                      },
                      onSwitchCamera: _media.switchCamera,
                      onToggleSpeaker: _media.toggleSpeaker,
                      onEndCall: () => _finish(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
