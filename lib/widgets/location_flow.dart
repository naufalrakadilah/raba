import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import 'auth_widgets.dart' show AppTextField;
import 'common_widgets.dart';

/// Menyimpan lokasi ke server. Kembalikan data terbaru (boleh `null` bila
/// tidak ada perubahan yang perlu ditampilkan).
typedef SaveLocation<T> = Future<T?> Function(
  String latitude,
  String longitude,
  String alamat,
);

/// Alur "Perbarui lokasi" / "Atur Lokasi Saya" untuk mitra dan pelanggan:
/// 1. jelaskan kenapa lokasi dibutuhkan, 2. minta izin & ambil GPS,
/// 3. konfirmasi alamat, 4. kirim ke `update-lat-long`.
///
/// Error izin / GPS ditampilkan sebagai SnackBar. [onLocating] dipanggil
/// saat GPS mulai & selesai dibaca (untuk indikator loading di tombol).
Future<T?> runLocationFlow<T>({
  required BuildContext context,
  required String reason,
  required String? initialAddress,
  required SaveLocation<T> save,
  ValueChanged<bool>? onLocating,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void toast(String message, {SnackBarAction? action}) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));

  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Izinkan akses lokasi'),
      content: Text(
        '$reason Lokasi hanya diambil saat Anda menekan tombol ini.',
        style: const TextStyle(fontSize: 16, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Nanti saja'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Lanjutkan'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return null;

  const location = LocationService();
  onLocating?.call(true);
  final ({String latitude, String longitude}) coords;
  try {
    coords = await location.currentCoordinates();
  } on LocationException catch (e) {
    onLocating?.call(false);
    final target = e.settings;
    toast(
      e.message,
      action: target == null
          ? null
          : SnackBarAction(
              label: 'Pengaturan',
              onPressed: () => location.openSettings(target),
            ),
    );
    return null;
  } on Object {
    onLocating?.call(false);
    toast(
      'Lokasi tidak dapat diambil. Pastikan sinyal GPS baik lalu coba lagi.',
    );
    return null;
  }
  onLocating?.call(false);
  if (!context.mounted) return null;

  final result = await showModalBottomSheet<_Saved<T>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _LocationSheet<T>(
      latitude: coords.latitude,
      longitude: coords.longitude,
      initialAddress: initialAddress ?? '',
      save: save,
    ),
  );
  if (result == null) return null;
  toast('Lokasi berhasil disimpan');
  return result.value;
}

/// Pembungkus supaya "disimpan tapi tanpa data" bisa dibedakan dari "batal".
class _Saved<T> {
  const _Saved(this.value);
  final T? value;
}

/// Konfirmasi alamat + koordinat lalu simpan.
class _LocationSheet<T> extends StatefulWidget {
  const _LocationSheet({
    required this.latitude,
    required this.longitude,
    required this.initialAddress,
    required this.save,
  });

  final String latitude;
  final String longitude;
  final String initialAddress;
  final SaveLocation<T> save;

  @override
  State<_LocationSheet<T>> createState() => _LocationSheetState<T>();
}

class _LocationSheetState<T> extends State<_LocationSheet<T>> {
  final _formKey = GlobalKey<FormState>();
  late final _address = TextEditingController(text: widget.initialAddress);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final value = await widget.save(
        widget.latitude,
        widget.longitude,
        _address.text,
      );
      if (mounted) Navigator.pop(context, _Saved<T>(value));
    } on SessionExpiredException {
      // Sudah diarahkan ke login.
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Simpan lokasi',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            InfoRow(label: 'Latitude', value: widget.latitude),
            InfoRow(label: 'Longitude', value: widget.longitude),
            const SizedBox(height: 16),
            AppTextField(
              label: 'Alamat domisili',
              hint: 'Contoh: Jl. Melati No. 1',
              controller: _address,
              maxLines: 3,
              keyboardType: TextInputType.streetAddress,
              textInputAction: TextInputAction.newline,
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'Alamat domisili wajib diisi'
                  : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 15, color: AppColors.error),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              height: 56,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.white,
                        ),
                      )
                    : const Text('Simpan lokasi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu lokasi: alamat + koordinat tersimpan, dan tombol untuk mengaturnya.
class LocationCard extends StatelessWidget {
  const LocationCard({
    super.key,
    required this.title,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.emptyText,
    required this.buttonLabel,
    required this.loading,
    required this.onPressed,
  });

  final String title;
  final String? address;
  final String? latitude;
  final String? longitude;
  final String emptyText;
  final String buttonLabel;
  final bool loading;
  final VoidCallback onPressed;

  bool get _hasLocation =>
      (latitude ?? '').isNotEmpty && (longitude ?? '').isNotEmpty;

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
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_hasLocation) ...[
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Alamat',
                    style: TextStyle(fontSize: 14, color: AppColors.textMuted),
                  ),
                  Text(
                    address ?? '-',
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            InfoRow(label: 'Koordinat', value: '$latitude, $longitude'),
          ] else
            Text(
              emptyText,
              style: const TextStyle(
                fontSize: 15,
                height: 1.5,
                color: AppColors.textMuted,
              ),
            ),
          const SizedBox(height: 14),
          SizedBox(
            height: 56,
            child: FilledButton.icon(
              onPressed: loading ? null : onPressed,
              icon: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.white,
                      ),
                    )
                  : const Icon(Icons.my_location, size: 22),
              label: Text(loading ? 'Mengambil lokasi…' : buttonLabel),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
