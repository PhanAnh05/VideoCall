import 'package:material_ui/material_ui.dart';

import 'screens/login_screen.dart';
import 'services/signaling_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(VideoCallFlutterApp(signalingService: SignalingService()));
}

class VideoCallFlutterApp extends StatelessWidget {
  final SignalingService signalingService;

  const VideoCallFlutterApp({
    super.key,
    required this.signalingService,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Video Call Flutter (Java BE)',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
        useMaterial3: true,
      ),
      home: LoginScreen(signalingService: signalingService),
    );
  }
}
