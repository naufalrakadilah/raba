import 'package:flutter/material.dart';

import '../../models/customer.dart';
import '../../services/auth_service.dart';
import '../../services/customer_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../profile_gate_screen.dart';
import 'customer_home_screen.dart' show setCustomerLocation;

/// Profil pelanggan: menampilkan data customer yang tersimpan di server.
/// Setiap dibuka (dan saat ditarik ke bawah) data diperiksa ulang lewat
/// `GET /api/v1/customer/get-by-user-id`.
///
/// Mengembalikan data terbaru lewat `Navigator.pop` supaya beranda ikut
/// diperbarui.
class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key, required this.customer});

  /// Data terakhir yang diketahui, ditampilkan selama pemeriksaan berjalan.
  final Customer customer;

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  late Customer _customer = widget.customer;
  bool _checking = true;
  String? _error;
  DateTime? _checkedAt;
  bool _locating = false;

  Future<void> _setLocation() async {
    final updated = await setCustomerLocation(
      context,
      _customer,
      onLocating: (v) {
        if (mounted) setState(() => _locating = v);
      },
    );
    if (updated != null && mounted) {
      setState(() {
        _customer = updated;
        _checkedAt = DateTime.now();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final c = await CustomerService.instance.getByUserId(_customer.idUser);
      if (!mounted) return;
      if (c == null) {
        // 404: data customer tidak ada lagi di server -> wajib dilengkapi.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const ProfileGateScreen(role: AppRole.pelanggan),
          ),
          (_) => false,
        );
        return;
      }
      setState(() {
        _customer = c;
        _checking = false;
        _checkedAt = DateTime.now();
      });
    } on SessionExpiredException {
      // Sudah diarahkan ke login.
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = errorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _customer;
    return PopScope<Customer>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_customer);
      },
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          title: const Text('Profil saya'),
          backgroundColor: AppColors.white,
          foregroundColor: AppColors.textDark,
          surfaceTintColor: Colors.transparent,
          leading: BackButton(
            onPressed: () => Navigator.of(context).pop(_customer),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: _check,
          color: AppColors.primary,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              _CheckBanner(
                checking: _checking,
                error: _error,
                checkedAt: _checkedAt,
                onRetry: _check,
              ),
              const SizedBox(height: 20),
              _Header(customer: c),
              const SizedBox(height: 24),
              _Section(
                title: 'Data diri',
                rows: [
                  ('Nama lengkap', c.namaLengkap),
                  ('Email', c.email),
                  ('Nomor HP', c.noHp),
                  ('Jenis kelamin', _gender(c.jenisKelamin)),
                  ('Bio', c.bio),
                ],
              ),
              const SizedBox(height: 16),
              _Section(
                title: 'Lokasi layanan',
                rows: [
                  ('Alamat domisili', c.alamatDomisili),
                  (
                    'Koordinat',
                    c.hasLocation ? '${c.latitude}, ${c.longitude}' : null,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              OutlineActionButton(
                label: _locating ? 'Mengambil lokasi…' : 'Atur Lokasi Saya',
                icon: Icons.my_location,
                onPressed: _locating ? () {} : _setLocation,
              ),
              const SizedBox(height: 16),
              _Section(
                title: 'Akun',
                rows: [
                  ('Kode pelanggan', c.kodeCustomer),
                  ('Status verifikasi', _capitalize(c.statusVerifikasi)),
                  ('Terdaftar sejak', _date(c.tanggalDaftar)),
                  ('Pesanan selesai', '${c.totalPesananSelesai ?? 0}'),
                ],
              ),
              const SizedBox(height: 28),
              OutlineActionButton(
                label: 'Keluar',
                icon: Icons.logout,
                onPressed: () => logoutToLogin(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Status pemeriksaan data ke server.
class _CheckBanner extends StatelessWidget {
  const _CheckBanner({
    required this.checking,
    required this.error,
    required this.checkedAt,
    required this.onRetry,
  });

  final bool checking;
  final String? error;
  final DateTime? checkedAt;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final (icon, color, bg, text) = switch ((checking, error)) {
      (true, _) => (
        null,
        AppColors.textMuted,
        AppColors.cream,
        'Memeriksa data di server…',
      ),
      (false, final String e) => (
        Icons.error_outline,
        AppColors.error,
        AppColors.terracottaTint,
        'Gagal memeriksa data. $e',
      ),
      _ => (
        Icons.verified_outlined,
        AppColors.deepTeal,
        AppColors.tealTint,
        'Data lengkap dan tersimpan di server'
            '${checkedAt == null ? '' : ' · diperiksa ${_time(checkedAt!)}'}',
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            if (icon == null)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.primary,
                ),
              )
            else
              Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 15, height: 1.4, color: color),
              ),
            ),
            if (!checking && error != null)
              TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.customer});

  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final name = customer.namaLengkap ?? '-';
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Row(
      children: [
        ExcludeSemantics(
          child: CircleAvatar(
            radius: 32,
            backgroundColor: AppColors.tealTint,
            child: Text(
              initial,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: AppColors.deepTeal,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                customer.kodeCustomer ?? '-',
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.rows});

  final String title;
  final List<(String, String?)> rows;

  @override
  Widget build(BuildContext context) {
    return OutlinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
          for (final (label, value) in rows) ...[
            const SizedBox(height: 14),
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value ?? 'Belum diisi',
                    style: TextStyle(
                      fontSize: 17,
                      height: 1.4,
                      fontWeight: value == null
                          ? FontWeight.w400
                          : FontWeight.w600,
                      color: value == null
                          ? AppColors.textMuted
                          : AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String? _gender(String? v) => switch (v?.toUpperCase()) {
  'L' => 'Laki-laki',
  'P' => 'Perempuan',
  _ => v,
};

String? _capitalize(String? s) =>
    s == null || s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

const _months = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', //
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

String? _date(DateTime? d) {
  if (d == null) return null;
  final l = d.toLocal();
  return '${l.day} ${_months[l.month - 1]} ${l.year}';
}

String _time(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';
