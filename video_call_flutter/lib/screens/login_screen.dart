import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/signaling_service.dart';
import 'user_list_screen.dart';

/// Màn hình 1: Nhập tên hiển thị và địa chỉ IP máy chủ Java Signaling.
class LoginScreen extends StatefulWidget {
  final SignalingService signalingService;

  const LoginScreen({super.key, required this.signalingService});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _prefUsername = 'username';
  static const _prefServer = 'server_address';
  static const _defaultServer = 'https://videocall-jid4.onrender.com';

  final _usernameController = TextEditingController();
  final _codeController = TextEditingController();
  final _serverController = TextEditingController(text: _defaultServer);

  bool _isConnecting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadSavedInputs();
  }

  Future<void> _loadSavedInputs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final savedUser = prefs.getString(_prefUsername);
    final savedServer = prefs.getString(_prefServer);
    if (savedUser != null && savedUser.isNotEmpty) {
      _usernameController.text = savedUser;
    }
    if (savedServer != null && savedServer.isNotEmpty) {
      _serverController.text = savedServer;
    }
  }

  Future<void> _connect() async {
    final username = _usernameController.text.trim();
    final server = _serverController.text.trim();

    if (username.isEmpty) {
      setState(() => _errorText = 'Vui lòng nhập tên hiển thị.');
      return;
    }
    if (server.isEmpty) {
      setState(() => _errorText = 'Vui lòng nhập địa chỉ máy chủ Java.');
      return;
    }

    setState(() {
      _isConnecting = true;
      _errorText = null;
    });

    try {
      await widget.signalingService.connectAndJoin(
        serverAddress: server,
        username: username,
        accessCode: _codeController.text,
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefUsername, username);
      await prefs.setString(_prefServer, server);

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              UserListScreen(signalingService: widget.signalingService),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e is FormatException
            ? e.message
            : e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _codeController.dispose();
    _serverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2563EB),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.videocam_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Video Call Cơ Bản',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Gọi qua Internet hoặc mạng nội bộ',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    color: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _usernameController,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Tên hiển thị',
                              hintText: 'Ví dụ: SinhVien1',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _serverController,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Địa chỉ máy chủ',
                              hintText: 'https://videocall-jid4.onrender.com',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.dns_outlined),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _codeController,
                            obscureText: true,
                            enableSuggestions: false,
                            autocorrect: false,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) =>
                                _isConnecting ? null : _connect(),
                            decoration: const InputDecoration(
                              labelText: 'Mã truy cập',
                              hintText: 'Để trống khi dùng mạng nội bộ',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.lock_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Máy chủ online (Render): nhập địa chỉ HTTPS (để trống mã nếu mở công khai). Cùng Wi-Fi: nhập IP máy tính kèm :8080 và để trống mã.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          if (_errorText != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _errorText!,
                              style: const TextStyle(
                                color: Color(0xFFEF4444),
                                fontSize: 13,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _isConnecting ? null : _connect,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              minimumSize: const Size.fromHeight(48),
                            ),
                            child: _isConnecting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Kết nối máy chủ',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                          if (_isConnecting) ...[
                            const SizedBox(height: 10),
                            const Text(
                              'Đang kết nối... (máy chủ online miễn phí có thể mất 30–50 giây để khởi động)',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
