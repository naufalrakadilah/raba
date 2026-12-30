import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import 'profile_gate_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialEmail});

  /// Diisi otomatis setelah registrasi berhasil.
  final String? initialEmail;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final AuthSession session;
    try {
      session = await AuthService.instance.signIn(
        email: _email.text,
        password: _password.text,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    // Berhasil: lanjut ke Cek Data Mitra / Pelanggan sesuai peran akun,
    // dan buang tumpukan halaman supaya kembali tidak membuka login lagi.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => ProfileGateScreen(role: session.appRole!),
      ),
      (_) => false,
    );
  }

  void _goToRegister(AppRole role) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => RegisterScreen(role: role)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 16),
                        const RabaHeader(),
                        const SizedBox(height: 28),
                        Semantics(
                          header: true,
                          child: const Text.rich(
                            TextSpan(
                              style: TextStyle(
                                fontSize: 40,
                                fontWeight: FontWeight.w700,
                                height: 1.4,
                                color: AppColors.textDark,
                              ),
                              children: [
                                TextSpan(text: 'Selamat datang\nkembali'),
                                TextSpan(
                                  text: '.',
                                  style: TextStyle(color: AppColors.gold),
                                ),
                              ],
                            ),
                            semanticsLabel: 'Selamat datang kembali.',
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Masuk untuk menikmati layanan pijat yang nyaman dan tepercaya.',
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 30),
                        AppTextField(
                          label: 'Email',
                          hint: 'Contoh: nama@email.com',
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          validator: validateEmail,
                        ),
                        const SizedBox(height: 26),
                        AppTextField(
                          label: 'Kata sandi',
                          hint: 'Masukkan kata sandi',
                          controller: _password,
                          isPassword: true,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          validator: (v) => (v ?? '').isEmpty
                              ? 'Kata sandi wajib diisi'
                              : null,
                        ),
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextLink(
                            label: 'Lupa kata sandi?',
                            fontSize: 17,
                            onTap: () => showHelpSheet(context),
                          ),
                        ),
                        const SizedBox(height: 28),
                        PrimaryButton(
                          label: 'Masuk',
                          loading: _loading,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 26),
                        AuthSwitchRow(
                          question: 'Belum punya akun?',
                          action: 'Daftar sekarang',
                          onTap: () => _goToRegister(AppRole.pelanggan),
                        ),
                        const SizedBox(height: 8),
                        AuthSwitchRow(
                          question: 'Ingin jadi mitra?',
                          action: 'Daftar sebagai mitra',
                          onTap: () => _goToRegister(AppRole.mitra),
                        ),
                        const Spacer(),
                        const SizedBox(height: 40),
                        Center(
                          child: TextLink(
                            label: 'Butuh bantuan? Hubungi pendamping',
                            fontSize: 16,
                            onTap: () => showHelpSheet(context),
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'Akses layanan dengan aman.\nData akun Anda tetap terlindungi.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
