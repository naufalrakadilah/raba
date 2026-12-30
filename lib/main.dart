import 'package:flutter/material.dart';

import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

final appNavigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Refresh token gagal di mana pun -> kembali ke login.
  AuthService.instance.onSessionExpired = () {
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    ScaffoldMessenger.of(nav.context).showSnackBar(
      const SnackBar(
        content: Text('Sesi Anda telah berakhir. Silakan masuk kembali.'),
      ),
    );
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  };
  runApp(const RabaApp());
}

class RabaApp extends StatelessWidget {
  const RabaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Raba',
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const SplashScreen(),
    );
  }
}
