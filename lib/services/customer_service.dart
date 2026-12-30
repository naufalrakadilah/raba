import '../config/api_config.dart';
import '../data/dummy_mitra.dart';
import '../models/customer.dart';
import '../models/mitra.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'user_service.dart';

/// Hasil Cek Data Pelanggan.
class CustomerCheckResult {
  const CustomerCheckResult(this.idUser, this.customer);

  final int idUser;

  /// `null` berarti data customer belum ada (server membalas 404).
  final Customer? customer;
}

/// Satu halaman daftar mitra untuk beranda pelanggan.
class MitraPage {
  const MitraPage(this.items, {required this.hasMore});

  final List<Mitra> items;
  final bool hasMore;
}

/// Endpoint `/api/v1/customer` (+ daftar mitra untuk beranda).
/// Semua lewat [AuthService.authorized].
class CustomerService {
  CustomerService({
    AuthService? auth,
    this.useDummyMitra = ApiConfig.useDummyMitra,
  })
    : _auth = auth ?? AuthService.instance,
      _users = UserService(auth: auth ?? AuthService.instance);

  static CustomerService instance = CustomerService();

  /// `true` = [listMitra] memakai [dummyMitra], bukan server.
  final bool useDummyMitra;

  final AuthService _auth;
  final UserService _users;

  /// Modul 2 Tugas 3: cari id user lalu ambil data customer-nya.
  Future<CustomerCheckResult> check() async {
    final idUser = await _users.currentUserId();
    final customer = await getByUserId(idUser);
    await _auth.saveIds(idUser: idUser, idCustomer: customer?.id);
    return CustomerCheckResult(idUser, customer);
  }

  /// 200 = data customer ada, 404 = belum ada (`null`).
  Future<Customer?> getByUserId(int idUser) async {
    try {
      final res = await _auth.authorized(
        'GET',
        '/api/v1/customer/get-by-user-id',
        query: {'id_user': '$idUser'},
      );
      return Customer.fromJson(unwrapMap(res));
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Modul 2 Tugas 4: lengkapi data pelanggan (`POST /api/v1/customer`).
  Future<Customer> create({
    required int idUser,
    required String namaLengkap,
    required String email,
    required String noHp,
    required String jenisKelamin,
    String? bio,
    String? alamatDomisili,
  }) async {
    try {
      final res = await _auth.authorized(
        'POST',
        '/api/v1/customer',
        body: {
          'id_user': idUser,
          'nama_lengkap': namaLengkap.trim(),
          'email': email.trim(),
          'no_hp': noHp.trim(),
          'jenis_kelamin': jenisKelamin,
          if ((bio ?? '').trim().isNotEmpty) 'bio': bio!.trim(),
          if ((alamatDomisili ?? '').trim().isNotEmpty)
            'alamat_domisili': alamatDomisili!.trim(),
        },
      );
      final customer = Customer.fromJson(unwrapMap(res));
      await _auth.saveIds(idUser: idUser, idCustomer: customer.id);
      return customer;
    } on ApiException catch (e) {
      switch (e.statusCode) {
        case 400:
          throw AuthException(
            'Data tidak valid${e.message == null ? '' : ': ${e.message}'}',
          );
        case 409:
          throw ProfileConflictException.fromMessage(e.message);
      }
      rethrow;
    } on FormatException {
      // 201 tapi isi balasan tidak dikenali: ambil ulang dari server.
      final customer = await getByUserId(idUser);
      if (customer == null) {
        throw const AuthException('Balasan server tidak dikenali');
      }
      await _auth.saveIds(idUser: idUser, idCustomer: customer.id);
      return customer;
    }
  }

  /// Modul 2 Tugas 6: simpan lokasi pelanggan sebagai tempat layanan
  /// (`PUT /api/v1/customer/update-lat-long`). Balasan 200 tanpa data
  /// customer diambil ulang dari server.
  Future<Customer?> updateLocation({
    required int idUser,
    required String latitude,
    required String longitude,
    required String alamatDomisili,
  }) async {
    final Object? res;
    try {
      res = await _auth.authorized(
        'PUT',
        '/api/v1/customer/update-lat-long',
        body: {
          'id_user': idUser,
          'latitude': latitude,
          'longitude': longitude,
          'alamat_domisili': alamatDomisili.trim(),
        },
      );
    } on ApiException catch (e) {
      throw AuthException(switch (e.statusCode) {
        400 => 'Data lokasi tidak valid',
        404 =>
          'Data pelanggan belum ada. Lengkapi data pelanggan terlebih dahulu.',
        _ => e.friendlyMessage,
      });
    }
    try {
      return Customer.fromJson(unwrapMap(res));
    } on FormatException {
      return getByUserId(idUser);
    }
  }

  /// Daftar mitra untuk beranda (`GET /api/v1/mitra`, Limit & Offset).
  Future<MitraPage> listMitra({int limit = 10, int offset = 0}) async {
    if (useDummyMitra) {
      return MitraPage(
        dummyMitra.skip(offset).take(limit).toList(),
        hasMore: offset + limit < dummyMitra.length,
      );
    }
    final res = await _auth.authorized(
      'GET',
      '/api/v1/mitra',
      query: {'Limit': '$limit', 'Offset': '$offset'},
    );
    final raw = extractList(res);
    final items = <Mitra>[];
    for (final m in raw) {
      try {
        items.add(Mitra.fromJson(m));
      } on FormatException {
        // Lewati baris yang tidak lengkap.
      }
    }
    // Server mengirim jumlah total ({"data": [...], "filtered_data": n,
    // "total_data": m}); bila tidak ada, tebak dari halaman yang penuh.
    final total = res is Map<String, dynamic>
        ? asInt(res['filtered_data']) ?? asInt(res['total_data'])
        : null;
    return MitraPage(
      items,
      hasMore: total != null
          ? offset + raw.length < total
          : raw.length >= limit,
    );
  }
}
