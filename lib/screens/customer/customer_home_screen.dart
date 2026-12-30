import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../../models/booking.dart';
import '../../models/customer.dart';
import '../../models/mitra.dart';
import '../../services/auth_service.dart';
import '../../services/booking_service.dart';
import '../../services/customer_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_widgets.dart' show PrimaryButton, showHelpSheet;
import '../../widgets/booking_widgets.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/location_flow.dart';
import '../profile_gate_screen.dart';
import 'booking_screen.dart';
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

  /// Saringan jenis kelamin mitra: `L`, `P`, atau `null` (semua).
  String? _gender;

  _HomeTab _tab = _HomeTab.beranda;
  List<Booking> _bookings = [];

  void _openMitra([String? gender]) => setState(() {
    _gender = gender;
    _tab = _HomeTab.mitra;
  });

  @override
  void initState() {
    super.initState();
    _loadMitra(reset: true);
    _loadBookings();
  }

  /// Pesanan aktif dulu (jadwal terdekat), lalu riwayat (terbaru).
  Future<void> _loadBookings() async {
    final all = await BookingService.instance.list(_customer.idUser);
    if (!mounted) return;
    final now = DateTime.now();
    final active = all.where((b) => b.isActive(now)).toList()
      ..sort((a, b) => a.jadwal.compareTo(b.jadwal));
    final history = all.where((b) => !b.isActive(now)).toList()
      ..sort((a, b) => b.jadwal.compareTo(a.jadwal));
    setState(() => _bookings = [...active, ...history]);
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _openMitraProfile(Mitra m) async {
    final book = await _showMitra(context, m, _distanceText(_customer, m));
    if (book != true || !mounted) return;
    final booking = await Navigator.of(context).push<Booking>(
      MaterialPageRoute(
        builder: (_) => BookingScreen(customer: _customer, mitra: m),
      ),
    );
    if (booking == null || !mounted) return;
    setState(() => _tab = _HomeTab.pesanan);
    await _loadBookings();
    if (mounted) _toast('Pesanan dibuat');
  }

  Future<void> _cancelBooking(Booking b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan pesanan?'),
        content: Text(
          '${b.namaMitra}, ${formatTanggal(b.jadwal)} pukul '
          '${formatJam(b.jadwal)}.',
          style: const TextStyle(fontSize: 16, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Jangan batalkan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    String message;
    try {
      await BookingService.instance.cancel(b);
      message = 'Pesanan dibatalkan';
    } on Object catch (e) {
      message = errorMessage(e);
    }
    await _loadBookings();
    if (mounted) _toast(message);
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
            builder: (_) => const ProfileGateScreen(),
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
    await Future.wait([_loadMitra(reset: true), _loadBookings()]);
  }

  Future<void> _copyCode() async {
    final code = _customer.kodeCustomer;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Kode pelanggan disalin')));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.teal,
        floatingActionButton: _tab != _HomeTab.beranda
            ? null
            : FloatingActionButton.extended(
                onPressed: _openMitra,
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.ink,
                shape: const StadiumBorder(),
                extendedPadding: const EdgeInsets.symmetric(horizontal: 26),
                icon: const Icon(Icons.search, size: 24),
                label: Text(
                  'Cari mitra',
                  style: AppTheme.inter(17, FontWeight.w700),
                ),
              ),
        // Geser juga dengan mouse, bukan hanya jari / trackpad.
        body: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            scrollbars: false,
            dragDevices: PointerDeviceKind.values.toSet(),
          ),
          child: Column(
            children: [
              _TopTabs(
                selected: _tab,
                onSelected: (tab) => tab == _HomeTab.mitra
                    ? _openMitra()
                    : setState(() => _tab = tab),
              ),
              Expanded(
                child: Material(
                  color: AppColors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: RefreshIndicator(
                    onRefresh: _reload,
                    color: AppColors.primary,
                    child: ListView(
                      key: ValueKey(_tab),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(
                        top: 24,
                        bottom: _tab == _HomeTab.beranda ? 112 : 32,
                      ),
                      children: switch (_tab) {
                        _HomeTab.mitra => _mitraTab(),
                        _HomeTab.beranda => _homeTab(),
                        _HomeTab.pesanan => _bookingTab(),
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _mitraTab() => [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('Pilih mitra pijat'),
          const SizedBox(height: 16),
          ..._mitraSection(),
        ],
      ),
    ),
  ];

  List<Widget> _bookingTab() => [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('Pesanan saya'),
          const SizedBox(height: 8),
          const Text(
            'Mode contoh: pesanan hanya tersimpan di perangkat ini dan belum '
            'dikirim ke mitra.',
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 18),
          if (_bookings.isEmpty) ...[
            Text(
              'Belum ada pesanan',
              style: AppTheme.inter(17, FontWeight.w700),
            ),
            const SizedBox(height: 14),
            OutlineActionButton(
              label: 'Pilih mitra',
              icon: Icons.search,
              onPressed: _openMitra,
            ),
          ],
          for (final b in _bookings) ...[
            BookingCard(booking: b, onCancel: () => _cancelBooking(b)),
            const SizedBox(height: 12),
          ],
        ],
      ),
    ),
  ];

  List<Widget> _homeTab() {
    final next = _bookings
        .where((b) => b.isActive(DateTime.now()))
        .firstOrNull;
    final c = _customer;
    final name = c.namaLengkap ?? AuthService.instance.session?.fullName ?? '';
    final featured = _mitra.take(4).toList();
    final others = _mitra.skip(4).toList();
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            _RoundButton(
              label: 'Profil saya',
              onTap: _openProfile,
              color: AppColors.deepTeal,
              child: Text(
                _initial(name),
                style: AppTheme.inter(
                  19,
                  FontWeight.w700,
                  color: AppColors.white,
                ),
              ),
            ),
            const Spacer(),
            _RoundButton(
              label: 'Bantuan',
              onTap: () => showHelpSheet(context),
              child: const Icon(Icons.headset_mic_outlined),
            ),
            const SizedBox(width: 12),
            _RoundButton(
              label: 'Muat ulang',
              onTap: _reload,
              child: const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _AccountDeck(
        greeting: '${_greeting(DateTime.now())}, $name',
        customer: c,
        locating: _locating,
        onSetLocation: _setLocation,
        onMitra: _openMitra,
        onProfile: _openProfile,
        onCopyCode: _copyCode,
        onHelp: () => showHelpSheet(context),
        onLogout: () => logoutToLogin(context),
      ),
      if (next != null) ...[
        const SizedBox(height: 32),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionTitle('Pesanan berikutnya'),
              const SizedBox(height: 14),
              Semantics(
                button: true,
                hint: 'Lihat semua pesanan',
                child: InkWell(
                  onTap: () => setState(() => _tab = _HomeTab.pesanan),
                  borderRadius: BorderRadius.circular(20),
                  child: BookingCard(booking: next),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 32),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),
        child: _SectionTitle('Mitra untuk Anda'),
      ),
      const SizedBox(height: 14),
      if (featured.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _mitraSection(),
          ),
        )
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, m) in featured.indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  _MitraTile(
                    mitra: m,
                    color: _MitraTile.colors[i % _MitraTile.colors.length],
                    distance: _distanceText(c, m),
                    onTap: () => _openMitraProfile(m),
                  ),
                ],
              ],
            ),
          ),
        ),
      if (others.isNotEmpty) ...[
        const SizedBox(height: 32),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: _SectionTitle('Mitra lainnya'),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final m in others)
                _MitraCircle(
                  mitra: m,
                  onTap: () => _openMitraProfile(m),
                ),
            ],
          ),
        ),
      ],
    ];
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
          'Belum ada mitra yang tersedia saat ini. Tarik ke bawah untuk '
          'memuat ulang.',
          style: TextStyle(
            fontSize: 16,
            height: 1.5,
            color: AppColors.textMuted,
          ),
        ),
      ];
    }
    final shown = [
      for (final m in _mitra)
        if (_gender == null || m.jenisKelamin?.toUpperCase() == _gender) m,
    ];
    return [
      // Saringan hanya berguna bila server mengirim jenis kelamin mitra.
      if (_mitra.any((m) => m.jenisKelamin != null)) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, label) in const [
              (null, 'Semua'),
              ('P', 'Perempuan'),
              ('L', 'Laki-laki'),
            ])
              ChoicePill(
                label: label,
                selected: _gender == value,
                onTap: () => setState(() => _gender = value),
              ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            _hasMore
                ? 'Belum ada yang cocok dari ${_mitra.length} mitra yang '
                      'dimuat. Muat lebih banyak untuk mencari lagi.'
                : 'Tidak ada mitra yang cocok dengan pilihan ini.',
            style: const TextStyle(
              fontSize: 16,
              height: 1.5,
              color: AppColors.textMuted,
            ),
          ),
        ),
      for (final m in shown) ...[
        _MitraCard(
          mitra: m,
          distance: _distanceText(_customer, m),
          onTap: () => _openMitraProfile(m),
        ),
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

String _initial(String? name) {
  final n = (name ?? '').trim();
  return n.isEmpty ? '?' : n.characters.first.toUpperCase();
}

/// Jarak garis lurus pelanggan - mitra, atau `null` bila salah satu
/// lokasinya belum diatur.
String? _distanceText(Customer c, Mitra m) {
  final points = [c.latitude, c.longitude, m.latitude, m.longitude]
      .map((v) => double.tryParse(v ?? ''))
      .toList();
  if (points.contains(null)) return null;
  final [lat1!, lng1!, lat2!, lng2!] = points;
  // 0,0 = belum diatur di server.
  if ((lat1 == 0 && lng1 == 0) || (lat2 == 0 && lng2 == 0)) return null;
  final km = Geolocator.distanceBetween(lat1, lng1, lat2, lng2) / 1000;
  if (km < 1) return 'Kurang dari 1 km';
  return km < 10
      ? '${km.toStringAsFixed(1).replaceAll('.', ',')} km'
      : '${km.round()} km';
}

String? _ratingText(Mitra m) {
  final r = m.ratingRataRata;
  return r == null || r == 0 ? null : '${r.toStringAsFixed(1)} dari 5';
}

String? _tarifText(Mitra m) {
  final t = m.tarifPerJam;
  return t == null || t == 0 ? null : '${formatRupiah(t.round())} per jam';
}

enum _HomeTab {
  mitra('Mitra', Icons.groups),
  beranda('Beranda', Icons.home),
  pesanan('Pesanan', Icons.receipt_long);

  const _HomeTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Pita atas: tiga tab pil dengan riak sentuhan ("raba") di baliknya.
class _TopTabs extends StatelessWidget {
  const _TopTabs({required this.selected, required this.onSelected});

  final _HomeTab selected;
  final ValueChanged<_HomeTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: CustomPaint(
        painter: const _TouchRipplePainter(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.paddingOf(context).top + 18,
            20,
            18,
          ),
          child: Row(
            children: [
              for (final tab in _HomeTab.values) ...[
                if (tab.index > 0) const SizedBox(width: 12),
                _TopTab(
                  icon: tab.icon,
                  label: tab.label,
                  selected: tab == selected,
                  onTap: () => onSelected(tab),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopTab extends StatelessWidget {
  const _TopTab({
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
    final color = selected ? AppColors.deepTeal : AppColors.white;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.white : AppColors.deepTeal,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Icon(icon, size: 24, color: color),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: AppTheme.inter(15, FontWeight.w700, color: color),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TouchRipplePainter extends CustomPainter {
  const _TouchRipplePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.82, size.height * 0.2);
    for (var i = 1; i <= 6; i++) {
      canvas.drawCircle(
        center,
        46.0 * i,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7.0 - i
          ..color = AppColors.white.withValues(alpha: 0.16 - i * 0.02),
      );
    }
  }

  @override
  bool shouldRepaint(_TouchRipplePainter oldDelegate) => false;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: AppTheme.inter(20, FontWeight.w700)),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.onTap,
    required this.child,
    this.color = AppColors.cream,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: color,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(dimension: 48, child: Center(child: child)),
          ),
        ),
      ),
    );
  }
}

/// Tab Lokasi / Akun beserta kartu gesernya.
class _AccountDeck extends StatefulWidget {
  const _AccountDeck({
    required this.greeting,
    required this.customer,
    required this.locating,
    required this.onSetLocation,
    required this.onMitra,
    required this.onProfile,
    required this.onCopyCode,
    required this.onHelp,
    required this.onLogout,
  });

  final String greeting;
  final Customer customer;
  final bool locating;
  final VoidCallback onSetLocation;
  final void Function([String? gender]) onMitra;
  final VoidCallback onProfile;
  final VoidCallback onCopyCode;
  final VoidCallback onHelp;
  final VoidCallback onLogout;

  @override
  State<_AccountDeck> createState() => _AccountDeckState();
}

class _AccountDeckState extends State<_AccountDeck> {
  final _pages = PageController(viewportFraction: 0.93);
  int _page = 0;
  bool _phoneVisible = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    final ready = c.hasLocation;
    final phone = c.noHp ?? 'Belum diisi';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              for (final (i, label) in const ['Lokasi', 'Akun'].indexed)
                _UnderlineTab(
                  label: label,
                  selected: _page == i,
                  onTap: () => _goTo(i),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            widget.greeting,
            style: const TextStyle(fontSize: 18, color: AppColors.textMuted),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          // Ikut membesar bila ukuran teks perangkat diperbesar.
          height: 176 + MediaQuery.textScalerOf(context).scale(100),
          child: PageView(
            controller: _pages,
            padEnds: false,
            onPageChanged: (i) => setState(() => _page = i),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: _DeckCard(
                  icon: Icons.location_on,
                  caption: ready ? 'Mitra datang ke' : 'Lokasi belum diatur',
                  value: ready
                      ? c.alamatDomisili ?? 'Lokasi tersimpan'
                      : 'Mitra perlu tahu alamat Anda',
                  actions: [
                    _QuickAction(
                      icon: Icons.my_location,
                      label: 'Atur lokasi',
                      highlight: !ready,
                      loading: widget.locating,
                      onTap: widget.onSetLocation,
                    ),
                    _QuickAction(
                      icon: Icons.woman,
                      label: 'Perempuan',
                      semanticLabel: 'Lihat mitra perempuan',
                      onTap: () => widget.onMitra('P'),
                    ),
                    _QuickAction(
                      icon: Icons.man,
                      label: 'Laki-laki',
                      semanticLabel: 'Lihat mitra laki-laki',
                      onTap: () => widget.onMitra('L'),
                    ),
                    _QuickAction(
                      icon: Icons.groups,
                      label: 'Semua',
                      semanticLabel: 'Lihat semua mitra',
                      onTap: widget.onMitra,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 20),
                child: _DeckCard(
                  icon: Icons.badge,
                  caption: 'Kode pelanggan ${c.kodeCustomer ?? '-'}',
                  value: _phoneVisible || c.noHp == null
                      ? phone
                      : '•' * phone.length,
                  valueLabel: _phoneVisible || c.noHp == null
                      ? 'Nomor HP $phone'
                      : 'Nomor HP disembunyikan',
                  trailing: _RoundButton(
                    label: _phoneVisible
                        ? 'Sembunyikan nomor HP'
                        : 'Tampilkan nomor HP',
                    color: AppColors.white,
                    onTap: () => setState(() => _phoneVisible = !_phoneVisible),
                    child: Icon(
                      _phoneVisible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                  actions: [
                    _QuickAction(
                      icon: Icons.person,
                      label: 'Profil',
                      onTap: widget.onProfile,
                    ),
                    _QuickAction(
                      icon: Icons.copy,
                      label: 'Salin kode',
                      onTap: widget.onCopyCode,
                    ),
                    _QuickAction(
                      icon: Icons.headset_mic,
                      label: 'Bantuan',
                      onTap: widget.onHelp,
                    ),
                    _QuickAction(
                      icon: Icons.logout,
                      label: 'Keluar',
                      onTap: widget.onLogout,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              for (var i = 0; i < 2; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(right: 8),
                  width: _page == i ? 36 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _page == i ? AppColors.teal : AppColors.tealBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UnderlineTab extends StatelessWidget {
  const _UnderlineTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 3,
                color: selected ? AppColors.teal : Colors.transparent,
              ),
            ),
          ),
          child: Text(
            label,
            style: AppTheme.inter(
              16,
              FontWeight.w700,
              color: selected ? AppColors.ink : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu bergaris: panel informasi di atas, empat aksi cepat di bawah.
class _DeckCard extends StatelessWidget {
  const _DeckCard({
    required this.icon,
    required this.caption,
    required this.value,
    required this.actions,
    this.valueLabel,
    this.trailing,
  });

  final IconData icon;
  final String caption;
  final String value;
  final String? valueLabel;
  final Widget? trailing;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return OutlinedCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.tealTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.deepTeal,
                        child: Icon(icon, size: 22, color: AppColors.white),
                      ),
                      const Spacer(),
                      ?trailing,
                    ],
                  ),
                  const Spacer(),
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    semanticsLabel: valueLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.inter(20, FontWeight.w700, height: 1.25),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              children: [
                for (final (i, action) in actions.indexed) ...[
                  if (i > 0)
                    const VerticalDivider(
                      width: 1,
                      indent: 16,
                      endIndent: 16,
                      color: AppColors.border,
                    ),
                  Expanded(child: action),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    this.highlight = false,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;

  /// Ikon berlatar emas: hal yang perlu dikerjakan lebih dulu.
  final bool highlight;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final action = loading ? null : onTap;
    return Semantics(
      button: true,
      enabled: !loading,
      label: loading ? 'Mengambil lokasi' : semanticLabel ?? label,
      excludeSemantics: true,
      onTap: action,
      child: InkWell(
        onTap: action,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: highlight ? AppColors.gold : AppColors.tealTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: loading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.deepTeal,
                        ),
                      )
                    : Icon(icon, size: 24, color: AppColors.deepTeal),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTheme.inter(13, FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu mitra berwarna di baris "Mitra untuk Anda".
class _MitraTile extends StatelessWidget {
  const _MitraTile({
    required this.mitra,
    required this.color,
    required this.distance,
    required this.onTap,
  });

  static const colors = [
    AppColors.deepTeal,
    AppColors.terracotta,
    AppColors.ochre,
  ];

  final Mitra mitra;
  final Color color;
  final String? distance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = [
      ?distance,
      _ratingText(mitra) ?? 'Belum ada ulasan',
      ?_tarifText(mitra),
    ];
    return MergeSemantics(
      child: Semantics(
        button: true,
        hint: 'Lihat profil mitra',
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 190,
              constraints: const BoxConstraints(minHeight: 176),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mitra.namaLengkap ?? 'Mitra',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.inter(
                      19,
                      FontWeight.w700,
                      color: AppColors.white,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final d in details)
                    Text(
                      d,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        color: AppColors.white,
                      ),
                    ),
                  const Spacer(),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: _MitraAvatar(mitra: mitra, size: 52),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MitraCircle extends StatelessWidget {
  const _MitraCircle({required this.mitra, required this.onTap});

  final Mitra mitra;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        hint: 'Lihat profil mitra',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 88,
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                _MitraAvatar(mitra: mitra, size: 64),
                const SizedBox(height: 8),
                Text(
                  mitra.namaLengkap ?? 'Mitra',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.inter(14, FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MitraAvatar extends StatelessWidget {
  const _MitraAvatar({required this.mitra, this.size = 60});

  final Mitra mitra;
  final double size;

  static const _tones = [
    (AppColors.tealTint, AppColors.deepTeal),
    (AppColors.goldTint, AppColors.ochre),
    (AppColors.terracottaTint, AppColors.terracotta),
  ];

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = _tones[mitra.id % _tones.length];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Text(
          _initial(mitra.namaLengkap),
          textScaler: TextScaler.noScaling,
          style: AppTheme.inter(
            size * 0.42,
            FontWeight.w700,
            color: foreground,
          ),
        ),
      ),
    );
  }
}

/// Ikon + teks pendek, mis. jarak atau rating.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 15, color: AppColors.textMuted),
          ),
        ),
      ],
    );
  }
}

class _MitraFacts extends StatelessWidget {
  const _MitraFacts({required this.mitra, required this.distance});

  final Mitra mitra;
  final String? distance;

  @override
  Widget build(BuildContext context) {
    final rating = _ratingText(mitra);
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        if (distance != null)
          _Fact(
            icon: Icons.near_me_outlined,
            text: distance!,
            color: AppColors.primary,
          ),
        if (rating != null)
          _Fact(icon: Icons.star_rounded, text: rating, color: AppColors.gold)
        else
          const Text(
            'Belum ada ulasan',
            style: TextStyle(fontSize: 15, color: AppColors.textMuted),
          ),
      ],
    );
  }
}

class _MitraCard extends StatelessWidget {
  const _MitraCard({
    required this.mitra,
    required this.distance,
    required this.onTap,
  });

  final Mitra mitra;
  final String? distance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tarif = _tarifText(mitra);
    return MergeSemantics(
      child: Semantics(
        button: true,
        hint: 'Lihat profil mitra',
        child: Material(
          color: AppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _MitraAvatar(mitra: mitra),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mitra.namaLengkap ?? 'Mitra',
                          style: AppTheme.inter(18, FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        _MitraFacts(mitra: mitra, distance: distance),
                        if (tarif != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            tarif,
                            style: AppTheme.inter(
                              16,
                              FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right, color: AppColors.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Profil singkat mitra dari data yang sudah dimuat di daftar.
/// Mengembalikan `true` bila pelanggan menekan Pesan.
Future<bool?> _showMitra(BuildContext context, Mitra mitra, String? distance) {
  final gender = switch (mitra.jenisKelamin?.toUpperCase()) {
    'L' => 'Laki-laki',
    'P' => 'Perempuan',
    _ => mitra.jenisKelamin,
  };
  final status = mitra.statusKetersediaan;
  final blocked = status != null && status.toLowerCase() != 'tersedia'
      ? 'Mitra sedang $status'
      : _tarifText(mitra) == null
      ? 'Tarif belum diatur'
      : null;
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _MitraAvatar(mitra: mitra, size: 76),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        mitra.namaLengkap ?? 'Mitra',
                        style: AppTheme.inter(23, FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 4),
                    _MitraFacts(mitra: mitra, distance: distance),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            mitra.bio ?? 'Mitra ini belum menulis perkenalan.',
            style: const TextStyle(
              fontSize: 16,
              height: 1.55,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 18),
          InfoRow(label: 'Tarif', value: _tarifText(mitra) ?? 'Belum diatur'),
          if (gender != null) InfoRow(label: 'Jenis kelamin', value: gender),
          if (status != null)
            InfoRow(
              label: 'Ketersediaan',
              value: '${status[0].toUpperCase()}${status.substring(1)}',
            ),
          InfoRow(
            label: 'Pesanan selesai',
            value: '${mitra.totalPesananSelesai ?? 0}',
          ),
          const SizedBox(height: 22),
          PrimaryButton(
            label: blocked ?? 'Pesan',
            onPressed: blocked == null
                ? () => Navigator.pop(context, true)
                : null,
          ),
        ],
      ),
    ),
  );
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
