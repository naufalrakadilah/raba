import 'package:flutter/material.dart';

import '../models/booking.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// Kartu pesanan. [onCancel] null = tanpa tombol batal.
class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.booking, this.onCancel});

  final Booking booking;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final now = DateTime.now();
    final label = b.statusLabel(now);
    return OutlinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                b.status == BookingStatus.menunggu && b.isActive(now)
                    ? StatusBadge.warning(label)
                    : StatusBadge.info(label),
                const SizedBox(height: 12),
                Text(
                  '${formatTanggal(b.jadwal)}, ${formatJam(b.jadwal)}',
                  style: AppTheme.inter(18, FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${b.namaMitra}, ${formatDurasi(b.durasiMenit)}',
                  style: const TextStyle(fontSize: 16, color: AppColors.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  b.alamat,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${formatRupiah(b.total)}, bayar tunai',
                  style: AppTheme.inter(
                    16,
                    FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          if (onCancel != null && b.canCancel(now)) ...[
            const SizedBox(height: 14),
            OutlineActionButton(
              label: 'Batalkan pesanan',
              icon: Icons.close,
              onPressed: onCancel!,
            ),
          ],
        ],
      ),
    );
  }
}
