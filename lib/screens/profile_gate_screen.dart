import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/customer_service.dart';
import '../services/mitra_service.dart';
import '../theme/app_theme.dart';
import 'complete_profile_screen.dart';
import 'customer/customer_home_screen.dart';
import 'login_screen.dart';
import 'therapist/therapist_home_screen.dart';

/// Cek Data Mitra / Cek Data Pelanggan: data ada -> halaman utama, belum
/// ada (404) -> Lengkapi Data. 401 ditangani AuthService (refresh / login).
class ProfileGateScreen extends StatefulWidget {
  const ProfileGateScreen({super.key, required this.role});

  final AppRole role;

  @override
  State<ProfileGateScreen> createState() => _ProfileGateScreenState();
}

class _ProfileGateScreenState extends State<ProfileGateScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<Widget> _resolve() async {
    switch (widget.role) {
      case AppRole.mitra:
        final r = await MitraService.instance.check();
        return r.mitra == null
            ? completeMitraScreen(r.idUser)
            : TherapistHomeScreen(mitra: r.mitra!);
      case AppRole.pelanggan:
        final r = await CustomerService.instance.check();
        return r.customer == null
            ? completeCustomerScreen(r.idUser)
            : CustomerHomeScreen(customer: r.customer!);
    }
  }

  Future<void> _check() async {
    setState(() => _error = null);
    try {
      final next = await _resolve();
      if (!mounted) return;
      // Ganti seluruh tumpukan supaya tombol kembali tidak membuka cek lagi.
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => next),
        (_) => false,
      );
    } on SessionExpiredException {
      // Sudah diarahkan ke login oleh AuthService.onSessionExpired.
    } on Object catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.role == AppRole.mitra ? 'mitra' : 'pelanggan';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: _error == null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: AppColors.primary),
                      const SizedBox(height: 20),
                      Text(
                        'Memeriksa data $label…',
                        style: const TextStyle(
                          fontSize: 17,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_outlined,
                        size: 48,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(height: 16),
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
                        onPressed: _check,
                        child: const Text('Coba lagi'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => logoutToLogin(context),
                        child: const Text('Keluar'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Lengkapi Data Mitra (Modul 1 Tugas 4).
Widget completeMitraScreen(int idUser) => CompleteProfileScreen(
  title: 'Lengkapi data mitra',
  subtitle:
      'Data ini akan diverifikasi oleh admin sebelum Anda menerima pesanan.',
  bioHint: 'Ceritakan singkat tentang diri dan keahlian Anda',
  addressHint: 'Alamat tempat tinggal',
  onSubmit: (input) async {
    final mitra = await MitraService.instance.create(
      idUser: idUser,
      namaLengkap: input.namaLengkap,
      email: input.email,
      noHp: input.noHp,
      jenisKelamin: input.jenisKelamin,
      bio: input.bio,
      alamatDomisili: input.alamatDomisili,
    );
    return TherapistHomeScreen(mitra: mitra);
  },
);

/// Lengkapi Data Pelanggan (Modul 2 Tugas 4).
Widget completeCustomerScreen(int idUser) => CompleteProfileScreen(
  title: 'Lengkapi data pelanggan',
  subtitle:
      'Lengkapi data Anda sebelum memesan layanan. Data ini membantu mitra '
      'menyiapkan layanan yang sesuai.',
  bioHint: 'Mis. kebutuhan khusus atau preferensi layanan',
  addressHint: 'Alamat yang akan menjadi lokasi layanan',
  onSubmit: (input) async {
    final customer = await CustomerService.instance.create(
      idUser: idUser,
      namaLengkap: input.namaLengkap,
      email: input.email,
      noHp: input.noHp,
      jenisKelamin: input.jenisKelamin,
      bio: input.bio,
      alamatDomisili: input.alamatDomisili,
    );
    return CustomerHomeScreen(customer: customer);
  },
);

/// Hapus seluruh sesi lalu kembali ke login.
Future<void> logoutToLogin(BuildContext context) async {
  await AuthService.instance.signOut();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (_) => false,
  );
}
