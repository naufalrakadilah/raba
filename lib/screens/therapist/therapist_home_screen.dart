import 'package:flutter/material.dart';

import '../../models/mitra.dart';
import '../../services/auth_service.dart';
import '../../services/mitra_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/location_flow.dart';
import '../login_screen.dart';
import '../profile_gate_screen.dart';

/// Halaman utama mitra: konten tab + navigasi bawah mengambang.
class TherapistHomeScreen extends StatefulWidget {
  const TherapistHomeScreen({super.key, required this.mitra});

  final Mitra mitra;

  @override
  State<TherapistHomeScreen> createState() => _TherapistHomeScreenState();
}

class _TherapistHomeScreenState extends State<TherapistHomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      _DashboardTab(initial: widget.mitra),
      const _ComingSoonTab(title: 'Jadwal'),
      const _ComingSoonTab(title: 'Aksesibilitas'),
    ];

    return Scaffold(
      backgroundColor: AppColors.white,
      extendBody: true,
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: _FloatingNavBar(
        index: _tab,
        onChanged: (i) => setState(() => _tab = i),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab Beranda (data dari GET /api/v1/mitra/get-by-user-id)
// ---------------------------------------------------------------------------

class _DashboardTab extends StatefulWidget {
  const _DashboardTab({required this.initial});

  final Mitra initial;

  @override
  State<_DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<_DashboardTab> {
  late Mitra _mitra = widget.initial;
  bool _locating = false;

  static String _greeting(DateTime now) {
    final h = now.hour;
    if (h < 11) return 'Selamat pagi';
    if (h < 15) return 'Selamat siang';
    if (h < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  void _toast(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  /// Tarik untuk memuat ulang data mitra dari server.
  Future<void> _reload() async {
    try {
      final m = await MitraService.instance.getByUserId(_mitra.idUser);
      if (!mounted) return;
      if (m == null) {
        // Data hilang di server: ulangi alur Cek Data Mitra.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const ProfileGateScreen(role: AppRole.mitra),
          ),
          (_) => false,
        );
        return;
      }
      setState(() => _mitra = m);
    } on SessionExpiredException {
      // Sudah diarahkan ke login.
    } on Object catch (e) {
      if (mounted) _toast(errorMessage(e));
    }
  }

  Future<void> _updateLocation() async {
    final updated = await runLocationFlow<Mitra>(
      context: context,
      reason:
          'Raba memakai lokasi GPS Anda agar pelanggan di sekitar dapat '
          'menemukan layanan Anda.',
      initialAddress: _mitra.alamatDomisili,
      onLocating: (v) {
        if (mounted) setState(() => _locating = v);
      },
      save: (lat, lng, alamat) async {
        final service = MitraService.instance;
        // Balasan 200 tanpa data mitra: ambil ulang dari server.
        return await service.updateLocation(
              idUser: _mitra.idUser,
              latitude: lat,
              longitude: lng,
              alamatDomisili: alamat,
            ) ??
            await service.getByUserId(_mitra.idUser);
      },
    );
    if (updated != null && mounted) setState(() => _mitra = updated);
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
    final m = _mitra;
    final name = m.namaLengkap ?? AuthService.instance.session?.fullName ?? '';
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _reload,
        color: AppColors.primary,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Ruang bawah supaya konten tidak tertutup navigasi mengambang.
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
          children: [
            const Eyebrow('Ruang mitra'),
            const SizedBox(height: 6),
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
              'Kode mitra: ${m.kodeMitra ?? '-'}',
              style: const TextStyle(fontSize: 15, color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            _VerificationCard(mitra: m),
            const SizedBox(height: 20),
            _StatsCard(mitra: m),
            const SizedBox(height: 20),
            LocationCard(
              title: 'Lokasi layanan',
              address: m.alamatDomisili,
              latitude: m.latitude,
              longitude: m.longitude,
              emptyText:
                  'Lokasi belum diatur. Perbarui lokasi agar pelanggan di '
                  'sekitar dapat menemukan Anda.',
              buttonLabel: 'Perbarui lokasi',
              loading: _locating,
              onPressed: _updateLocation,
            ),
            const SizedBox(height: 28),
            OutlineActionButton(
              label: 'Keluar',
              icon: Icons.logout,
              onPressed: _logout,
            ),
          ],
        ),
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({required this.mitra});

  final Mitra mitra;

  @override
  Widget build(BuildContext context) {
    final status = mitra.statusVerifikasi ?? 'pending';
    final pending = mitra.isPending;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: pending ? AppColors.goldTint : AppColors.tealTint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Status verifikasi',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                pending
                    ? StatusBadge.warning(_capitalize(status))
                    : StatusBadge.info(_capitalize(status)),
              ],
            ),
            if (pending) ...[
              const SizedBox(height: 12),
              const Text(
                'Akun Anda sedang menunggu verifikasi admin. Anda akan bisa '
                'menerima pesanan setelah data diverifikasi.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: AppColors.textDark,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.mitra});

  final Mitra mitra;

  @override
  Widget build(BuildContext context) {
    final rating = mitra.ratingRataRata;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.deepTeal,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          _StatRow(
            label: 'Status ketersediaan',
            value: _capitalize(mitra.statusKetersediaan ?? '-'),
          ),
          _StatRow(
            label: 'Rating rata-rata',
            value: rating == null
                ? 'Belum ada'
                : '${rating.toStringAsFixed(1)} / 5'
                      '${mitra.totalUlasan == null ? '' : ' (${mitra.totalUlasan} ulasan)'}',
          ),
          _StatRow(
            label: 'Pesanan selesai',
            value: '${mitra.totalPesananSelesai ?? 0}',
            last: true,
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 15, color: AppColors.tealTint),
              ),
            ),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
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

String _capitalize(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

// ---------------------------------------------------------------------------
// Navigasi bawah & tab sementara
// ---------------------------------------------------------------------------

class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _items = [
    (icon: Icons.home_outlined, label: 'Beranda'),
    (icon: Icons.calendar_month_outlined, label: 'Jadwal'),
    (icon: Icons.accessible_forward_outlined, label: 'Aksesibilitas'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: _NavItem(
                  icon: _items[i].icon,
                  label: _items[i].label,
                  selected: i == index,
                  onTap: () => onChanged(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.tealTint : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 60,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ComingSoonTab extends StatelessWidget {
  const _ComingSoonTab({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Eyebrow('Ruang mitra'),
            const SizedBox(height: 6),
            Semantics(
              header: true,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Halaman ini segera tersedia.',
              style: TextStyle(fontSize: 16, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
