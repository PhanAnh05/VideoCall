import 'dart:convert';
import 'dart:io';

/// LAN vẫn dùng cổng 8080. Tên miền Internet mặc định dùng TLS.
Uri signalingUri(String address) {
  final value = address.trim().isEmpty ? '10.0.2.2:8080' : address.trim();
  final explicitScheme = value.contains('://');
  final uri = Uri.tryParse(explicitScheme ? value : 'ws://$value');
  if (uri == null ||
      !const ['ws', 'wss', 'http', 'https'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
    throw const FormatException('Địa chỉ máy chủ không hợp lệ.');
  }
  final ip = InternetAddress.tryParse(uri.host);
  final local =
      ip != null || uri.host == 'localhost' || uri.host.endsWith('.local');
  final secure = explicitScheme
      ? uri.scheme == 'https' || uri.scheme == 'wss'
      : !local;
  var path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  if (!path.endsWith('/ws/signaling')) path += '/ws/signaling';
  return Uri(
    scheme: secure ? 'wss' : 'ws',
    host: uri.host,
    port: uri.hasPort ? uri.port : (secure ? null : 8080),
    path: path,
  );
}

const defaultIceServers = <Map<String, dynamic>>[
  {
    'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'],
  },
];

class ConnectionConfig {
  final Uri socket;
  final String _code;

  ConnectionConfig(String address, String code)
    : socket = signalingUri(address),
      _code = code.trim() {
    if (_code.isNotEmpty && socket.scheme != 'wss') {
      throw const FormatException(
        'Hãy dùng HTTPS hoặc WSS khi nhập mã truy cập.',
      );
    }
  }

  Map<String, String> get headers =>
      _code.isEmpty ? {} : {'Authorization': 'Bearer $_code'};

  Uri get iceUri => socket.replace(
    scheme: 'https',
    path: socket.path.replaceFirst(RegExp(r'/ws/signaling$'), '/api/ice'),
  );

  // Lấy thông tin TURN mới cho mỗi cuộc gọi. Không lưu mã hoặc thông tin TURN.
  Future<List<Map<String, dynamic>>> iceServers() async {
    if (socket.scheme != 'wss') return defaultIceServers;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      return await _requestIce(client).timeout(const Duration(seconds: 10));
    } catch (_) {
      if (_code.isEmpty) return defaultIceServers;
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<List<Map<String, dynamic>>> _requestIce(HttpClient client) async {
    final request = await client.getUrl(iceUri);
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    final response = await request.close();
    if (response.statusCode != 200) {
      throw const HttpException('Không thể tải cấu hình ICE.');
    }
    final data = jsonDecode(await utf8.decoder.bind(response).join());
    final servers = (data['iceServers'] as List).cast<Map<String, dynamic>>();
    return servers.isEmpty ? defaultIceServers : servers;
  }
}
