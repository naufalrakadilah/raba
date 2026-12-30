import 'package:flutter/material.dart';

import '../../models/customer.dart';
import '../../models/mitra.dart';
import '../../services/auth_service.dart';
import '../../services/customer_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/location_flow.dart';
import '../profile_gate_screen.dart';
import 'customer_profile_screen.dart';

/// Modul 2 Tugas 3: Beranda Pelanggan. Data dari
/// `GET /api/v1/customer/get-by-user-id` dan `GET /api/v1/mitra`.
class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key, required this.customer});

  final Customer customer;

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  static const _pageSize = 10;

  late Customer _customer = widget.customer;
  bool _locating = false;

  final List<Mitra> _mitra = [];
  bool _mitraLoading = true;
  bool _hasMore = false;
  String? _mitraError;

  @override
  void initState() {
    super.initState();
    _loadMitra(reset: true);
  }

  static String _greeting(DateTime now) {
    final h = now.hour;
    if (h < 11) return 'Selamat pagi';
    if (h < 15) return 'Selamat siang';
    if (h < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  Future<void> _loadMitra({bool reset = false}) async {
    setState(() {
      _mitraLoading = true;
      _mitraError = null;
    });
    try {
      final page = await CustomerService.instance.listMitra(
        limit: _pageSize,
        offset: reset ? 0 : _mitra.length,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _mitra.clear();
        _mitra.addAll(page.items);
        _hasMore = page.hasMore;
        _mitraLoading = false;
      });
    } on SessionExpiredException {
      // Sudah diarahkan ke login.
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _mitraLoading = false;
        _mitraError = errorMessage(e);
      });
    }
  }

  /// Modul 2 Tugas 6: Atur Lokasi Saya.
  Future<void> _setLocation() async {
    final updated = await setCustomerLocation(
      context,
      _customer,
      onLocating: (v) {
        if (mounted) setState(() => _locating = v);
      },
    );
    if (updated != null && mounted) setState(() => _customer = updated);
  }

  Future<void> _openProfile() async {
    final updated = await Navigator.of(context).push<Customer>(
      MaterialPageRoute(
        builder: (_) => CustomerProfileScreen(customer: _customer),
      ),
    );
    if (updated != null && mounted) setState(() => _customer = updated);
  }

  /// Tarik untuk memuat ulang profil dan daftar mitra.
  Future<void> _reload() async {
    try {
      final c = await CustomerService.instance.getByUserId(_customer.idUser);
      if (!mounted) return;
      if (c == null) {
        // Data hilang di server: ulangi alur Cek Data Pelanggan.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const ProfileGateScreen(role: AppRole.pelanggan),
          ),
          (_) => false,
        );
        return;
      }
      setState(() => _customer = c);
    } on SessionExpiredException {
      return;
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(errorMessage(e))));
      }
    }
    await _loadMitra(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final c = _customer;
    final name = c.namaLengkap ?? AuthService.instance.session?.fullName ?? '';
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _reload,
          color: AppColors.primary,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            children: [
              Row(
                children: [
                  const Expanded(child: Eyebrow('Beranda pelanggan')),
                  TextButton.icon(
                    onPressed: _openProfile,
                    icon: const Icon(Icons.person_outline, size: 22),
                    label: const Text('Profil'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => logoutToLogin(context),
                    icon: const Icon(Icons.logout, size: 20),
                    label: const Text('Keluar'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Semantics(
                header: true,
                child: Text(
                  '${_greeting(DateTime.now())}, $name',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Kode pelanggan: ${c.kodeCustomer ?? '-'}',
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              _ProfileSummary(customer: c),
              const SizedBox(height: 16),
              LocationCard(
                title: 'Lokasi layanan',
                address: c.alamatDomisili,
                latitude: c.latitude,
                longitude: c.longitude,
                emptyText:
                    'Lokasi belum diatur. Atur lokasi Anda sebagai tempat '
                    'mitra datang memberikan layanan.',
                buttonLabel: 'Atur Lokasi Saya',
                loading: _locating,
                onPressed: _setLocation,
              ),
              const SizedBox(height: 28),
              Semantics(
                header: true,
                child: const Text(
                  'Mitra tersedia',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ..._mitraSection(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _mitraSection() {
    if (_mitra.isEmpty && _mitraLoading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      ];
    }
    if (_mitra.isEmpty && _mitraError != null) {
      return [_MitraError(message: _mitraError!, onRetry: _loadMitra)];
    }
    if (_mitra.isEmpty) {
      return const [
        Text(
          'Belum ada mitra yang tersedia saat ini.',
          style: TextStyle(fontSize: 16, color: AppColors.textMuted),
        ),
      ];
    }
    return [
      for (final m in _mitra) ...[
        _MitraCard(mitra: m),
        const SizedBox(height: 12),
      ],
      if (_mitraError != null)
        _MitraError(message: _mitraError!, onRetry: _loadMitra)
      else if (_hasMore)
        OutlineActionButton(
          label: _mitraLoading ? 'Memuat…' : 'Muat lebih banyak',
          icon: Icons.expand_more,
          onPressed: _mitraLoading ? () {} : _loadMitra,
        ),
    ];
  }
}

class _ProfileSummary extends StatelessWidget {
  const _ProfileSummary({required this.customer});

  final Customer customer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.deepTeal,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ringkasan profil',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.tealTint,
            ),
          ),
          const SizedBox(height: 14),
          _SummaryRow(label: 'No. HP', value: customer.noHp ?? '-'),
          _SummaryRow(
            label: 'Alamat domisili',
            value: customer.alamatDomisili ?? 'Belum diisi',
          ),
          _SummaryRow(
            label: 'Pesanan selesai',
            value: '${customer.totalPesananSelesai ?? 0}',
            last: true,
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.last = false,
  });

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.tealBorder,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              flex: 2,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MitraCard extends StatelessWidget {
  const _MitraCard({required this.mitra});

  final Mitra mitra;

  @override
  Widget build(BuildContext context) {
    final rating = mitra.ratingRataRata;
    final tarif = mitra.tarifPerJam;
    final ratingText = rating == null || rating == 0
        ? 'Belum ada rating'
        : '${rating.toStringAsFixed(1)} dari 5';
    final tarifText = tarif == null || tarif == 0
        ? 'Tarif belum diatur'
        : '${formatRupiah(tarif.round())} per jam';
    return MergeSemantics(
      child: OutlinedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              mitra.namaLengkap ?? 'Mitra',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 20,
                  color: AppColors.gold,
                  semanticLabel: 'Rating',
                ),
                const SizedBox(width: 4),
                Text(
                  ratingText,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tarifText,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MitraError extends StatelessWidget {
  const _MitraError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: const TextStyle(fontSize: 15, color: AppColors.error),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    );
  }
}

/// Alur Atur Lokasi Saya untuk pelanggan (dipakai beranda & profil).
Future<Customer?> setCustomerLocation(
  BuildContext context,
  Customer customer, {
  ValueChanged<bool>? onLocating,
}) => runLocationFlow<Customer>(
  context: context,
  reason:
      'Raba memakai lokasi GPS Anda sebagai tempat layanan, supaya mitra '
      'tahu ke mana harus datang.',
  initialAddress: customer.alamatDomisili,
  onLocating: onLocating,
  save: (lat, lng, alamat) => CustomerService.instance.updateLocation(
    idUser: customer.idUser,
    latitude: lat,
    longitude: lng,
    alamatDomisili: alamat,
  ),
);
