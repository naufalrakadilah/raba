import 'package:flutter/material.dart';

import '../../models/booking.dart';
import '../../models/customer.dart';
import '../../models/mitra.dart';
import '../../services/auth_service.dart' show errorMessage;
import '../../services/booking_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_widgets.dart' show AppTextField, PrimaryButton;
import '../../widgets/common_widgets.dart';

/// Form pesanan. Mengembalikan [Booking] lewat `Navigator.pop` bila jadi.
class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, required this.customer, required this.mitra});

  final Customer customer;

  /// Harus sudah punya tarif.
  final Mitra mitra;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  static const _durations = [60, 90, 120];
  static const _firstHour = 8;
  static const _lastHour = 20;

  final _formKey = GlobalKey<FormState>();
  late final _address = TextEditingController(
    text: widget.customer.alamatDomisili ?? '',
  );
  final _note = TextEditingController();

  int _duration = _durations.first;
  late DateTime _day = _days.first;
  DateTime? _slot;
  bool _slotMissing = false;

  int get _tarif => widget.mitra.tarifPerJam!.round();
  int get _total => Booking.hitungTotal(_tarif, _duration);

  /// Tujuh hari ke depan; hari ini dilewati bila jamnya sudah habis.
  List<DateTime> get _days {
    final now = DateTime.now();
    return [
      for (var i = 0; i < 8; i++) DateTime(now.year, now.month, now.day + i),
    ].where((d) => _slotsOf(d).isNotEmpty).take(7).toList();
  }

  /// Jam mulai yang bisa dipilih, paling cepat satu jam dari sekarang.
  static List<DateTime> _slotsOf(DateTime day) {
    final earliest = DateTime.now().add(const Duration(hours: 1));
    return [
      for (var h = _firstHour; h <= _lastHour; h++)
        DateTime(day.year, day.month, day.day, h),
    ].where((t) => t.isAfter(earliest)).toList();
  }

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    if (d == DateTime(now.year, now.month, now.day)) return 'Hari ini';
    if (d == DateTime(now.year, now.month, now.day + 1)) return 'Besok';
    return formatTanggal(d);
  }

  @override
  void dispose() {
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState!.validate();
    setState(() => _slotMissing = _slot == null);
    if (_slot == null || !valid) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _slot == null
                  ? 'Pilih jam kedatangan mitra dulu'
                  : 'Alamat wajib diisi',
            ),
          ),
        );
      return;
    }
    final note = _note.text.trim();
    final draft = Booking(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      idUser: widget.customer.idUser,
      idMitra: widget.mitra.id,
      namaMitra: widget.mitra.namaLengkap ?? 'Mitra',
      tarifPerJam: _tarif,
      durasiMenit: _duration,
      jadwal: _slot!,
      alamat: _address.text.trim(),
      catatan: note.isEmpty ? null : note,
    );
    final saved = await showModalBottomSheet<Booking>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SummarySheet(draft: draft),
    );
    if (saved != null && mounted) Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final slots = _slotsOf(_day);
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: Text(
          'Pesan ${widget.mitra.namaLengkap ?? 'mitra'}',
          style: AppTheme.inter(20, FontWeight.w700),
        ),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.textDark,
        surfaceTintColor: Colors.transparent,
      ),
      bottomNavigationBar: Material(
        color: AppColors.white,
        shape: const Border(top: BorderSide(color: AppColors.border)),
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InfoRow(
                label: 'Total ${formatDurasi(_duration)}',
                value: formatRupiah(_total),
              ),
              const SizedBox(height: 10),
              PrimaryButton(label: 'Lihat ringkasan', onPressed: _review),
            ],
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Label('Berapa lama?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in _durations)
                    ChoicePill(
                      label: formatDurasi(d),
                      selected: d == _duration,
                      onTap: () => setState(() => _duration = d),
                    ),
                ],
              ),
              const SizedBox(height: 28),
              const _Label('Hari apa?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in _days)
                    ChoicePill(
                      label: _dayLabel(d),
                      selected: d == _day,
                      onTap: () => setState(() {
                        _day = d;
                        _slot = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 28),
              const _Label('Jam berapa mitra datang?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in slots)
                    ChoicePill(
                      label: formatJam(t),
                      selected: t == _slot,
                      onTap: () => setState(() {
                        _slot = t;
                        _slotMissing = false;
                      }),
                    ),
                ],
              ),
              if (_slotMissing) ...[
                const SizedBox(height: 8),
                const Text(
                  'Pilih salah satu jam',
                  style: TextStyle(fontSize: 15, color: AppColors.error),
                ),
              ],
              const SizedBox(height: 28),
              AppTextField(
                label: 'Alamat kedatangan',
                hint: 'Contoh: Jl. Melati No. 1',
                controller: _address,
                maxLines: 3,
                keyboardType: TextInputType.streetAddress,
                textInputAction: TextInputAction.newline,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Alamat wajib diisi' : null,
              ),
              const SizedBox(height: 24),
              AppTextField(
                label: 'Catatan untuk mitra (boleh kosong)',
                hint: 'Contoh: pegal di punggung bawah',
                controller: _note,
                maxLines: 3,
                maxLength: 200,
                textInputAction: TextInputAction.newline,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      header: true,
      child: Text(text, style: AppTheme.inter(17, FontWeight.w700)),
    ),
  );
}

class _SummarySheet extends StatefulWidget {
  const _SummarySheet({required this.draft});

  final Booking draft;

  @override
  State<_SummarySheet> createState() => _SummarySheetState();
}

class _SummarySheetState extends State<_SummarySheet> {
  bool _saving = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await BookingService.instance.create(widget.draft);
      if (mounted) Navigator.of(context).pop(saved);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.draft;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Ringkasan pesanan',
              style: AppTheme.inter(22, FontWeight.w700),
            ),
          ),
          const SizedBox(height: 18),
          for (final (label, value) in [
            ('Mitra', b.namaMitra),
            (
              'Jadwal',
              '${formatTanggal(b.jadwal)}, ${formatJam(b.jadwal)} '
                  '(${formatDurasi(b.durasiMenit)})',
            ),
            ('Alamat', b.alamat),
            if (b.catatan != null) ('Catatan', b.catatan!),
            (
              'Total, bayar tunai ke mitra',
              '${formatDurasi(b.durasiMenit)} × '
                  '${formatRupiah(b.tarifPerJam)} = ${formatRupiah(b.total)}',
            ),
          ])
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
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
                      value,
                      style: AppTheme.inter(17, FontWeight.w600, height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 15, color: AppColors.error),
                ),
              ),
            ),
          const SizedBox(height: 6),
          PrimaryButton(
            label: 'Pesan sekarang',
            loading: _saving,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
