import '../services/api_client.dart';

/// Data pelanggan dari API (`domain.Customer`).
class Customer {
  const Customer({
    required this.id,
    required this.idUser,
    this.kodeCustomer,
    this.namaLengkap,
    this.email,
    this.noHp,
    this.jenisKelamin,
    this.bio,
    this.alamatDomisili,
    this.latitude,
    this.longitude,
    this.totalPesananSelesai,
    this.statusVerifikasi,
    this.tanggalDaftar,
  });

  final int id;
  final int idUser;
  final String? kodeCustomer;
  final String? namaLengkap;
  final String? email;
  final String? noHp;
  final String? jenisKelamin;
  final String? bio;
  final String? alamatDomisili;
  final String? latitude;
  final String? longitude;
  final int? totalPesananSelesai;
  final String? statusVerifikasi;
  final DateTime? tanggalDaftar;

  bool get hasLocation =>
      (latitude ?? '').isNotEmpty && (longitude ?? '').isNotEmpty;

  factory Customer.fromJson(Map<String, dynamic> j) {
    final id = asInt(j['id']);
    final idUser = asInt(j['id_user']);
    if (id == null || idUser == null) {
      throw const FormatException('Data customer tidak lengkap');
    }
    return Customer(
      id: id,
      idUser: idUser,
      kodeCustomer: _str(j['kode_customer']),
      namaLengkap: _str(j['nama_lengkap']),
      email: _str(j['email']),
      noHp: _str(j['no_hp']),
      jenisKelamin: _str(j['jenis_kelamin']),
      bio: _str(j['bio']),
      alamatDomisili: _str(j['alamat_domisili']),
      latitude: _str(j['latitude']),
      longitude: _str(j['longitude']),
      totalPesananSelesai: asInt(j['total_pesanan_selesai']),
      statusVerifikasi: _str(j['status_verifikasi']),
      tanggalDaftar: DateTime.tryParse(
        _str(j['tanggal_daftar']) ?? _str(j['created_at']) ?? '',
      ),
    );
  }
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}
