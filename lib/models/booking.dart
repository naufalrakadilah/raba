enum BookingStatus {
  menunggu('Menunggu konfirmasi'),
  diterima('Diterima'),
  selesai('Selesai'),
  dibatalkan('Dibatalkan');

  const BookingStatus(this.label);
  final String label;
}

/// Satu pesanan pijat pelanggan.
class Booking {
  const Booking({
    required this.id,
    required this.idUser,
    required this.idMitra,
    required this.namaMitra,
    required this.tarifPerJam,
    required this.durasiMenit,
    required this.jadwal,
    required this.alamat,
    this.catatan,
    this.status = BookingStatus.menunggu,
  });

  final String id;
  final int idUser;
  final int idMitra;
  final String namaMitra;
  final int tarifPerJam;
  final int durasiMenit;
  final DateTime jadwal;
  final String alamat;
  final String? catatan;
  final BookingStatus status;

  int get total => hitungTotal(tarifPerJam, durasiMenit);

  static int hitungTotal(int tarifPerJam, int durasiMenit) =>
      (tarifPerJam * durasiMenit / 60).round();

  /// Masih menunggu / diterima dan waktunya belum lewat.
  bool isActive(DateTime now) =>
      (status == BookingStatus.menunggu || status == BookingStatus.diterima) &&
      jadwal.add(Duration(minutes: durasiMenit)).isAfter(now);

  /// Hanya bisa dibatalkan selama belum diterima mitra.
  bool canCancel(DateTime now) =>
      status == BookingStatus.menunggu && isActive(now);

  String statusLabel(DateTime now) =>
      status == BookingStatus.menunggu && !isActive(now)
      ? 'Jadwal terlewat'
      : status.label;

  Booking withStatus(BookingStatus status) => Booking(
    id: id,
    idUser: idUser,
    idMitra: idMitra,
    namaMitra: namaMitra,
    tarifPerJam: tarifPerJam,
    durasiMenit: durasiMenit,
    jadwal: jadwal,
    alamat: alamat,
    catatan: catatan,
    status: status,
  );

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
    id: j['id'] as String,
    idUser: j['id_user'] as int,
    idMitra: j['id_mitra'] as int,
    namaMitra: j['nama_mitra'] as String,
    tarifPerJam: j['tarif_per_jam'] as int,
    durasiMenit: j['durasi_menit'] as int,
    jadwal: DateTime.parse(j['jadwal'] as String).toLocal(),
    alamat: j['alamat'] as String,
    catatan: j['catatan'] as String?,
    status: BookingStatus.values.byName(j['status'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'id_user': idUser,
    'id_mitra': idMitra,
    'nama_mitra': namaMitra,
    'tarif_per_jam': tarifPerJam,
    'durasi_menit': durasiMenit,
    'jadwal': jadwal.toUtc().toIso8601String(),
    'alamat': alamat,
    'catatan': catatan,
    'status': status.name,
  };
}

const _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _bulan = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', //
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

/// Mis. "Kamis, 31 Desember".
String formatTanggal(DateTime d) =>
    '${_hari[d.weekday - 1]}, ${d.day} ${_bulan[d.month - 1]}';

/// Mis. "14.00".
String formatJam(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

/// Mis. "1,5 jam".
String formatDurasi(int menit) => menit % 60 == 0
    ? '${menit ~/ 60} jam'
    : '${(menit / 60).toStringAsFixed(1).replaceAll('.', ',')} jam';
