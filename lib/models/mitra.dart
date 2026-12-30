import '../services/api_client.dart';

/// Data mitra dari API (`domain.Mitra`).
class Mitra {
  const Mitra({
    required this.id,
    required this.idUser,
    this.kodeMitra,
    this.namaLengkap,
    this.email,
    this.noHp,
    this.jenisKelamin,
    this.bio,
    this.statusVerifikasi,
    this.statusKetersediaan,
    this.latitude,
    this.longitude,
    this.alamatDomisili,
    this.tarifPerJam,
    this.ratingRataRata,
    this.totalUlasan,
    this.totalPesananSelesai,
  });

  final int id;
  final int idUser;
  final String? kodeMitra;
  final String? namaLengkap;
  final String? email;
  final String? noHp;
  final String? jenisKelamin;
  final String? bio;
  final String? statusVerifikasi;
  final String? statusKetersediaan;
  final String? latitude;
  final String? longitude;
  final String? alamatDomisili;
  final double? tarifPerJam;
  final double? ratingRataRata;
  final int? totalUlasan;
  final int? totalPesananSelesai;

  bool get isPending =>
      (statusVerifikasi ?? 'pending').trim().toLowerCase() == 'pending';

  bool get hasLocation =>
      (latitude ?? '').trim().isNotEmpty && (longitude ?? '').trim().isNotEmpty;

  factory Mitra.fromJson(Map<String, dynamic> j) {
    final id = asInt(j['id']);
    final idUser = asInt(j['id_user']);
    if (id == null || idUser == null) {
      throw const FormatException('Data mitra tidak lengkap');
    }
    return Mitra(
      id: id,
      idUser: idUser,
      kodeMitra: _str(j['kode_mitra']),
      namaLengkap: _str(j['nama_lengkap']),
      email: _str(j['email']),
      noHp: _str(j['no_hp']),
      jenisKelamin: _str(j['jenis_kelamin']),
      bio: _str(j['bio']),
      statusVerifikasi: _str(j['status_verifikasi']),
      statusKetersediaan: _str(j['status_ketersediaan']),
      latitude: _str(j['latitude']),
      longitude: _str(j['longitude']),
      alamatDomisili: _str(j['alamat_domisili']),
      tarifPerJam: asDouble(j['tarif_per_jam']),
      ratingRataRata: asDouble(j['rating_rata_rata']),
      totalUlasan: asInt(j['total_ulasan']),
      totalPesananSelesai: asInt(j['total_pesanan_selesai']),
    );
  }
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}
