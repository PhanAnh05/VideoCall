import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/signaling_service.dart';
import '../models/signal_message.dart';
import 'group_call_screen.dart';
import 'login_screen.dart';
import 'video_call_screen.dart';

/// Màn hình 2: Hiển thị danh sách thiết bị đang trực tuyến và nhận cuộc gọi đến.
class UserListScreen extends StatefulWidget {
  final SignalingService signalingService;

  const UserListScreen({super.key, required this.signalingService});

  @override
  State<UserListScreen> createState() => _UserListScreenState();
}

class _UserListScreenState extends State<UserListScreen> {
  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];
  List<String> _otherUsers = <String>[];
  bool _incomingDialogVisible = false;
  bool _inCallScreen = false;
  bool _selecting = false;
  bool _preparing = false;
  final Set<String> _selected = {};
  String? _invite;
  String? _incomingPeer;

  @override
  void initState() {
    super.initState();
    _applyUsersList(widget.signalingService.latestOnlineUsers);
    _subs.add(widget.signalingService.groupEvents.listen(_onGroup));

    _subs.add(
      widget.signalingService.onlineUsersStream.listen(_applyUsersList),
    );
    _subs.add(
      widget.signalingService.incomingCallStream.listen(_onIncomingCall),
    );
    _subs.add(
      widget.signalingService.callEndedStream.listen((event) {
        if (event.from == _incomingPeer) {
          _incomingPeer = null;
          if (_incomingDialogVisible && _invite == null && mounted) {
            Navigator.of(context, rootNavigator: true).pop();
          }
        }
        if (!_inCallScreen && event.reason.isNotEmpty && mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(event.reason)));
        }
      }),
    );
    _subs.add(
      widget.signalingService.disconnectedStream.listen((reason) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(reason)));
        _navigateToLogin();
      }),
    );
  }

  void _applyUsersList(List<String> allUsers) {
    final myName = widget.signalingService.currentUsername;
    final filtered = allUsers.where((u) => u != myName).toList();
    if (mounted) {
      setState(() {
        _otherUsers = filtered;
        _selected.removeWhere(
          (u) =>
              !filtered.contains(u) || !widget.signalingService.canGroupCall(u),
        );
      });
    }
  }

  Future<bool> _ensureCameraAndMicPermissions() async {
    final statuses = await [Permission.camera, Permission.microphone].request();

    final camGranted = statuses[Permission.camera]?.isGranted ?? false;
    final micGranted = statuses[Permission.microphone]?.isGranted ?? false;
    if (!camGranted || !micGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cần cấp quyền Camera và Micro để thực hiện cuộc gọi Video.',
            ),
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _startOutgoingCall(String peerName) async {
    if (_preparing || _inCallScreen || _incomingDialogVisible) return;
    _preparing = true;
    try {
      if (!await _ensureCameraAndMicPermissions()) return;
      if (!mounted || _incomingDialogVisible) return;

      await _openVideoCallScreen(peerName: peerName, isCaller: true);
    } finally {
      _preparing = false;
    }
  }

  void _leave(String id) => widget.signalingService.sendGroup(
    SignalMessage(type: SignalType.groupLeave, groupId: id),
  );

  Future<void> _onGroup(SignalMessage msg) async {
    if (!mounted) return;
    final id = msg.groupId!;
    if (msg.type == SignalType.groupEnd && id == _invite) {
      _invite = null;
      if (_incomingDialogVisible) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      return;
    }
    if (msg.type != SignalType.groupInvite) return;
    if (_inCallScreen || _incomingDialogVisible || _preparing) {
      _leave(id);
      return;
    }
    _invite = id;
    _incomingDialogVisible = true;
    final others = [...?msg.pending]
      ..remove(widget.signalingService.currentUsername);
    final join = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Cuộc gọi nhóm'),
        content: SingleChildScrollView(
          child: Text(
            '${msg.from} mời bạn gọi video cùng ${others.join(", ")}.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Từ chối'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tham gia'),
          ),
        ],
      ),
    );
    _incomingDialogVisible = false;
    if (!mounted || _invite != id) return;
    if (join == true) {
      await _openGroup(incoming: id);
    } else {
      _invite = null;
      _leave(id);
    }
  }

  Future<void> _openGroup({String? incoming}) async {
    if (_preparing || _inCallScreen || _incomingDialogVisible) return;
    _preparing = true;
    try {
      final allowed = await _ensureCameraAndMicPermissions();
      if (!mounted || incoming != _invite || _incomingDialogVisible) return;
      _invite = null;
      if (!allowed) {
        if (incoming != null) _leave(incoming);
        return;
      }
      if (incoming == null && _selected.length < 2) return;
      final random = Random.secure();
      final id =
          incoming ??
          List.generate(
            16,
            (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
          ).join();
      final targets = incoming == null ? _selected.toList() : null;
      setState(() {
        _inCallScreen = true;
        _selecting = false;
        _selected.clear();
      });
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GroupCallScreen(
            service: widget.signalingService,
            groupId: id,
            invitees: targets,
          ),
        ),
      );
    } finally {
      _inCallScreen = false;
      _preparing = false;
    }
  }

  Future<void> _onIncomingCall(String fromUser) async {
    if (!mounted) return;
    if (_incomingDialogVisible || _inCallScreen || _preparing) {
      widget.signalingService.sendCallReject(fromUser, 'Người nhận đang bận.');
      return;
    }
    _incomingPeer = fromUser;
    _incomingDialogVisible = true;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cuộc gọi video đến'),
        content: Text('$fromUser đang gọi video cho bạn. Bạn có muốn trả lời?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'Từ chối',
              style: TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Trả lời'),
          ),
        ],
      ),
    );

    _incomingDialogVisible = false;
    if (!mounted) return;
    if (_incomingPeer != fromUser) {
      _incomingPeer = null;
      return;
    }

    if (accepted == true) {
      _preparing = true;
      bool allowed = false;
      try {
        allowed = await _ensureCameraAndMicPermissions();
        if (!mounted || _incomingPeer != fromUser) return;
      } finally {
        _preparing = false;
        _incomingPeer = null;
      }
      if (allowed) {
        await _openVideoCallScreen(peerName: fromUser, isCaller: false);
      } else {
        widget.signalingService.sendCallReject(
          fromUser,
          'Người nhận chưa cấp quyền Camera/Micro.',
        );
      }
    } else {
      _incomingPeer = null;
      if (accepted == false) {
        widget.signalingService.sendCallReject(
          fromUser,
          'Người nhận đã từ chối cuộc gọi.',
        );
      }
    }
  }

  Future<void> _openVideoCallScreen({
    required String peerName,
    required bool isCaller,
  }) async {
    _inCallScreen = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoCallScreen(
          signalingService: widget.signalingService,
          peerName: peerName,
          isCaller: isCaller,
        ),
      ),
    );
    _inCallScreen = false;
  }

  Future<void> _logout() async {
    await widget.signalingService.disconnect();
    if (mounted) {
      _navigateToLogin();
    }
  }

  void _navigateToLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(signalingService: widget.signalingService),
      ),
      (_) => false,
    );
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myName = widget.signalingService.currentUsername ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 1,
        title: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: Color(0xFF22C55E),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Xin chào, $myName',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _logout,
            child: const Text(
              'Thoát',
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 12, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _selecting ? 'Chọn 2–3 người' : 'Đang trực tuyến',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
                TextButton.icon(
                  icon: Icon(_selecting ? Icons.close : Icons.groups_rounded),
                  label: Text(_selecting ? 'Hủy' : 'Gọi nhóm'),
                  onPressed: () => setState(() {
                    _selecting = !_selecting;
                    _selected.clear();
                  }),
                ),
              ],
            ),
          ),
          Expanded(
            child: _otherUsers.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                        'Chưa có thiết bị nào khác trực tuyến.\nHãy mở ứng dụng trên thiết bị thứ 2 và kết nối cùng máy chủ.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: Color(0xFF64748B),
                          height: 1.4,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    itemCount: _otherUsers.length,
                    itemBuilder: (context, index) {
                      final peer = _otherUsers[index];
                      final capable = widget.signalingService.canGroupCall(
                        peer,
                      );
                      final checked = _selected.contains(peer);
                      final enabled =
                          capable && (checked || _selected.length < 3);
                      void toggle() => setState(() {
                        if (checked) {
                          _selected.remove(peer);
                        } else if (enabled) {
                          _selected.add(peer);
                        }
                      });
                      return Card(
                        color: Colors.white,
                        elevation: 0.5,
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        child: ListTile(
                          onTap: _selecting && enabled ? toggle : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            child: Text(
                              peer[0].toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            peer,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          subtitle: _selecting && !capable
                              ? const Text('Cần cập nhật ứng dụng')
                              : const Row(
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      size: 8,
                                      color: Color(0xFF22C55E),
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Trực tuyến',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                          trailing: _selecting
                              ? Checkbox(
                                  value: checked,
                                  onChanged: enabled ? (_) => toggle() : null,
                                )
                              : FilledButton.icon(
                                  onPressed: () => _startOutgoingCall(peer),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF2563EB),
                                  ),
                                  icon: const Icon(
                                    Icons.videocam_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Gọi Video'),
                                ),
                        ),
                      );
                    },
                  ),
          ),
          if (_selecting)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _selected.length >= 2
                        ? () => _openGroup()
                        : null,
                    icon: const Icon(Icons.videocam_rounded),
                    label: Text(
                      _selected.length < 2
                          ? 'Đã chọn ${_selected.length}/3'
                          : 'Gọi nhóm ${_selected.length + 1} người',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
