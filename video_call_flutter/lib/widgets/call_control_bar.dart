import 'package:material_ui/material_ui.dart';

/// Thanh nút điều khiển ở đáy màn hình Video Call:
/// Micro, Camera, Đổi camera, Loa ngoài và Kết thúc cuộc gọi.
class CallControlBar extends StatelessWidget {
  final bool micEnabled;
  final bool camEnabled;
  final bool speakerOn;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleCam;
  final VoidCallback onSwitchCamera;
  final VoidCallback onToggleSpeaker;
  final VoidCallback onEndCall;

  const CallControlBar({
    super.key,
    required this.micEnabled,
    required this.camEnabled,
    required this.speakerOn,
    required this.onToggleMic,
    required this.onToggleCam,
    required this.onSwitchCamera,
    required this.onToggleSpeaker,
    required this.onEndCall,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _CircleActionButton(
          icon: micEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
          tooltip: 'Bật/Tắt Micro',
          active: micEnabled,
          onPressed: onToggleMic,
        ),
        const SizedBox(width: 12),
        _CircleActionButton(
          icon: camEnabled ? Icons.videocam_rounded : Icons.videocam_off_rounded,
          tooltip: 'Bật/Tắt Camera',
          active: camEnabled,
          onPressed: onToggleCam,
        ),
        const SizedBox(width: 12),
        _CircleActionButton(
          icon: Icons.cameraswitch_rounded,
          tooltip: 'Đổi Camera trước/sau',
          active: true,
          onPressed: onSwitchCamera,
        ),
        const SizedBox(width: 12),
        _CircleActionButton(
          icon: speakerOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
          tooltip: 'Bật/Tắt Loa ngoài',
          active: speakerOn,
          onPressed: onToggleSpeaker,
        ),
        const SizedBox(width: 14),
        SizedBox(
          width: 60,
          height: 60,
          child: FloatingActionButton(
            heroTag: 'endCallBtn',
            backgroundColor: const Color(0xFFEF4444),
            foregroundColor: Colors.white,
            elevation: 2,
            shape: const CircleBorder(),
            onPressed: onEndCall,
            tooltip: 'Kết thúc cuộc gọi',
            child: const Icon(Icons.call_end_rounded, size: 28),
          ),
        ),
      ],
    );
  }
}

class _CircleActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onPressed;

  const _CircleActionButton({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 52,
      child: IconButton.filled(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: active
              ? const Color(0xCC334155)
              : const Color(0xCCDC2626),
          foregroundColor: Colors.white,
        ),
        icon: Icon(icon, size: 24),
      ),
    );
  }
}
