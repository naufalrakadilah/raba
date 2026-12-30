import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.role = AppRole.pelanggan});

  /// Peran yang didaftarkan; id_user_role dikirim otomatis dari sini.
  final AppRole role;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _agreed = false;
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String get _title =>
      widget.role == AppRole.mitra ? 'Daftar mitra Raba' : 'Daftar akun Raba';

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Setujui Syarat & Ketentuan terlebih dahulu'),
        ),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await AuthService.instance.signUp(
        role: widget.role,
        fullName: _name.text,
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
    setState(() => _loading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Akun berhasil dibuat. Silakan masuk.')),
    );
    _goToLogin(email: _email.text.trim());
  }

  void _goToLogin({String? email}) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => LoginScreen(initialEmail: email)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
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
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          color: AppColors.textDark,
                        ),
                        children: [
                          TextSpan(text: _title),
                          const TextSpan(
                            text: '.',
                            style: TextStyle(color: AppColors.gold),
                          ),
                        ],
                      ),
                      semanticsLabel: '$_title.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.role == AppRole.mitra
                        ? 'Bergabung sebagai terapis mitra Raba.'
                        : 'Buat akun untuk memesan layanan pijat yang nyaman '
                              'dan tepercaya.',
                    style: const TextStyle(
                      fontSize: 18,
                      height: 1.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 30),
                  AppTextField(
                    label: 'Nama lengkap',
                    hint: 'Masukkan nama lengkap',
                    controller: _name,
                    keyboardType: TextInputType.name,
                    autofillHints: const [AutofillHints.name],
                    validator: (v) {
                      final value = (v ?? '').trim();
                      if (value.isEmpty) {
                        return 'Nama lengkap wajib diisi';
                      }
                      if (value.length > 250) {
                        return 'Nama lengkap maksimal 250 karakter';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),
                  AppTextField(
                    label: 'Email',
                    hint: 'Contoh: nama@email.com',
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    validator: validateEmail,
                  ),
                  const SizedBox(height: 24),
                  AppTextField(
                    label: 'Kata sandi',
                    hint: 'Minimal 8 karakter',
                    controller: _password,
                    isPassword: true,
                    autofillHints: const [AutofillHints.newPassword],
                    validator: (v) => (v ?? '').length < 8
                        ? 'Kata sandi minimal 8 karakter'
                        : null,
                  ),
                  const SizedBox(height: 24),
                  AppTextField(
                    label: 'Konfirmasi kata sandi',
                    hint: 'Ulangi kata sandi',
                    controller: _confirm,
                    isPassword: true,
                    textInputAction: TextInputAction.done,
                    validator: (v) =>
                        v != _password.text ? 'Kata sandi tidak sama' : null,
                  ),
                  const SizedBox(height: 22),
                  _TermsCheckbox(
                    value: _agreed,
                    onChanged: (v) => setState(() => _agreed = v),
                  ),
                  const SizedBox(height: 32),
                  PrimaryButton(
                    label: 'Daftar akun',
                    loading: _loading,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 26),
                  AuthSwitchRow(
                    question: 'Sudah punya akun?',
                    action: 'Masuk',
                    onTap: _goToLogin,
                  ),
                  const SizedBox(height: 56),
                  Center(
                    child: TextLink(
                      label: 'Butuh bantuan? Hubungi pendamping',
                      fontSize: 16,
                      onTap: () => showHelpSheet(context),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 32,
              height: 32,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: AppColors.primary,
                side: const BorderSide(color: AppColors.textMuted, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: AppColors.textMuted,
                  ),
                  children: [
                    const TextSpan(text: 'Saya menyetujui '),
                    TextSpan(
                      text: 'Syarat & Ketentuan serta Kebijakan Privasi Raba.',
                      style: const TextStyle(color: AppColors.primary),
                      recognizer: TapGestureRecognizer()
                        ..onTap = () => showHelpSheet(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
