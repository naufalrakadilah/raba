import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import 'login_screen.dart';

/// Isian form Lengkapi Data (sama untuk mitra dan pelanggan).
typedef ProfileInput = ({
  String namaLengkap,
  String email,
  String noHp,
  String jenisKelamin,
  String bio,
  String alamatDomisili,
});

/// Lengkapi Data Mitra (Modul 1 Tugas 4) / Pelanggan (Modul 2 Tugas 4).
/// Tidak bisa kembali ke halaman utama sebelum data tersimpan.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.bioHint,
    required this.addressHint,
    required this.onSubmit,
  });

  final String title;
  final String subtitle;
  final String bioHint;
  final String addressHint;

  /// Simpan ke server lalu kembalikan halaman tujuan (beranda/halaman
  /// utama). Lempar [ProfileConflictException] untuk 409.
  final Future<Widget> Function(ProfileInput input) onSubmit;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: AuthService.instance.session?.fullName ?? '',
  );
  late final _email = TextEditingController(
    text: AuthService.instance.session?.email ?? '',
  );
  final _phone = TextEditingController();
  final _bio = TextEditingController();
  final _address = TextEditingController();
  String? _gender;
  bool _genderError = false;
  bool _loading = false;

  // Error dari server (409) per kolom.
  String? _emailError;
  String? _phoneError;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _bio, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _emailError = null;
      _phoneError = null;
      _genderError = _gender == null;
    });
    final valid = _formKey.currentState!.validate();
    if (!valid || _gender == null) return;

    setState(() => _loading = true);
    try {
      final next = await widget.onSubmit((
        namaLengkap: _name.text,
        email: _email.text,
        noHp: _phone.text,
        jenisKelamin: _gender!,
        bio: _bio.text,
        alamatDomisili: _address.text,
      ));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Data berhasil disimpan')));
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => next),
        (_) => false,
      );
    } on SessionExpiredException {
      // Sudah diarahkan ke login.
    } on ProfileConflictException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (e.fields.contains(ProfileField.email)) _emailError = e.message;
        if (e.fields.contains(ProfileField.noHp)) _phoneError = e.message;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  Future<void> _logout() async {
    await AuthService.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Lengkapi data terlebih dahulu')),
          );
      },
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  RabaHeader(backLabel: 'Keluar', onBack: _logout),
                  const SizedBox(height: 28),
                  Semantics(
                    header: true,
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.subtitle,
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 28),
                  AppTextField(
                    label: 'Nama lengkap',
                    hint: 'Masukkan nama lengkap',
                    controller: _name,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    validator: (v) {
                      final value = (v ?? '').trim();
                      if (value.isEmpty) return 'Nama lengkap wajib diisi';
                      if (value.length > 120) {
                        return 'Nama lengkap maksimal 120 karakter';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    label: 'Email',
                    hint: 'Contoh: nama@email.com',
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    errorText: _emailError,
                    onChanged: (_) {
                      if (_emailError != null) {
                        setState(() => _emailError = null);
                      }
                    },
                    validator: validateEmail,
                  ),
                  const SizedBox(height: 24),
                  AppTextField(
                    label: 'Nomor HP',
                    hint: 'Contoh: 081234567890',
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    errorText: _phoneError,
                    onChanged: (_) {
                      if (_phoneError != null) {
                        setState(() => _phoneError = null);
                      }
                    },
                    validator: (v) {
                      final value = (v ?? '').trim();
                      if (value.isEmpty) return 'Nomor HP wajib diisi';
                      if (!RegExp(r'^\d+$').hasMatch(value)) {
                        return 'Nomor HP hanya boleh angka';
                      }
                      if (value.length < 9 || value.length > 15) {
                        return 'Nomor HP 9–15 digit';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),
                  _GenderField(
                    value: _gender,
                    showError: _genderError,
                    onChanged: (v) => setState(() {
                      _gender = v;
                      _genderError = false;
                    }),
                  ),
                  const SizedBox(height: 24),
                  AppTextField(
                    label: 'Bio (opsional)',
                    hint: widget.bioHint,
                    controller: _bio,
                    maxLines: 5,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 24),
                  AppTextField(
                    label: 'Alamat domisili (opsional)',
                    hint: widget.addressHint,
                    controller: _address,
                    maxLines: 4,
                    keyboardType: TextInputType.streetAddress,
                    textInputAction: TextInputAction.newline,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 32),
                  PrimaryButton(
                    label: 'Simpan data',
                    loading: _loading,
                    onPressed: _submit,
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

class _GenderField extends StatelessWidget {
  const _GenderField({
    required this.value,
    required this.showError,
    required this.onChanged,
  });

  final String? value;
  final bool showError;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Jenis kelamin',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 8),
        RadioGroup<String>(
          groupValue: value,
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          child: const Column(
            children: [
              RadioListTile<String>(
                value: 'L',
                title: Text('Laki-laki', style: TextStyle(fontSize: 17)),
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
              ),
              RadioListTile<String>(
                value: 'P',
                title: Text('Perempuan', style: TextStyle(fontSize: 17)),
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
              ),
            ],
          ),
        ),
        if (showError)
          Semantics(
            liveRegion: true,
            child: const Text(
              'Pilih jenis kelamin',
              style: TextStyle(fontSize: 13, color: AppColors.error),
            ),
          ),
      ],
    );
  }
}
