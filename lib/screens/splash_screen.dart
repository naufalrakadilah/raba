import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';
import 'profile_gate_screen.dart';

/// Splash: token tersimpan & valid (`/auth/check`)? -> Cek Data Mitra,
/// selain itu -> Login.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    final auth = AuthService.instance;
    try {
      final session = await auth.restoreSession();
      final role = session?.appRole;
      final valid = role != null && await auth.checkToken();
      if (!valid) await auth.signOut();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) =>
              valid ? ProfileGateScreen(role: role) : const LoginScreen(),
        ),
      );
    } on AuthException catch (e) {
      // Biasanya gagal koneksi: jangan hapus sesi, biarkan coba lagi.
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: const Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w700,
                        color: AppColors.deepTeal,
                      ),
                      children: [
                        TextSpan(text: 'Raba'),
                        TextSpan(
                          text: '.',
                          style: TextStyle(color: AppColors.gold),
                        ),
                      ],
                    ),
                    semanticsLabel: 'Raba',
                  ),
                ),
                const SizedBox(height: 28),
                if (_error == null)
                  Semantics(
                    label: 'Memuat',
                    child: const CircularProgressIndicator(
                      color: AppColors.primary,
                    ),
                  )
                else ...[
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.5,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _start,
                    child: const Text('Coba lagi'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
