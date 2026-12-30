import '../models/mitra.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'user_service.dart';

/// Hasil Cek Data Mitra.
class MitraCheckResult {
  const MitraCheckResult(this.idUser, this.mitra);

  final int idUser;

  /// `null` berarti data mitra belum ada (server membalas 404).
  final Mitra? mitra;
}

/// Endpoint `/api/v1/mitra`. Semua lewat [AuthService.authorized] supaya
/// token & 401 ditangani di satu tempat.
class MitraService {
  MitraService({AuthService? auth})
    : _auth = auth ?? AuthService.instance,
      _users = UserService(auth: auth ?? AuthService.instance);

  static MitraService instance = MitraService();

  final AuthService _auth;
  final UserService _users;

  /// Tugas 3: cari id user lalu ambil data mitranya.
  Future<MitraCheckResult> check() async {
    final idUser = await _users.currentUserId();
    final mitra = await getByUserId(idUser);
    await _auth.saveIds(idUser: idUser, idMitra: mitra?.id);
    return MitraCheckResult(idUser, mitra);
  }

  /// 200 = data mitra ada, 404 = belum ada (`null`).
  Future<Mitra?> getByUserId(int idUser) async {
    try {
      final res = await _auth.authorized(
        'GET',
        '/api/v1/mitra/get-by-user-id',
        query: {'id_user': '$idUser'},
      );
      return Mitra.fromJson(unwrapMap(res));
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Tugas 4: lengkapi data mitra (`POST /api/v1/mitra`).
  Future<Mitra> create({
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
        '/api/v1/mitra',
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
      final mitra = Mitra.fromJson(unwrapMap(res));
      await _auth.saveIds(idUser: idUser, idMitra: mitra.id);
      return mitra;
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
      final mitra = await getByUserId(idUser);
      if (mitra == null) {
        throw const AuthException('Balasan server tidak dikenali');
      }
      await _auth.saveIds(idUser: idUser, idMitra: mitra.id);
      return mitra;
    }
  }

  /// Tugas 6: simpan lokasi (`PUT /api/v1/mitra/update-lat-long`).
  Future<Mitra?> updateLocation({
    required int idUser,
    required String latitude,
    required String longitude,
    required String alamatDomisili,
  }) async {
    try {
      final res = await _auth.authorized(
        'PUT',
        '/api/v1/mitra/update-lat-long',
        body: {
          'id_user': idUser,
          'latitude': latitude,
          'longitude': longitude,
          'alamat_domisili': alamatDomisili.trim(),
        },
      );
      try {
        return Mitra.fromJson(unwrapMap(res));
      } on FormatException {
        return null; // Tersimpan, tapi balasan tanpa data mitra.
      }
    } on ApiException catch (e) {
      throw AuthException(switch (e.statusCode) {
        400 => 'Data lokasi tidak valid',
        404 => 'Data mitra belum ada. Lengkapi data mitra terlebih dahulu.',
        _ => e.friendlyMessage,
      });
    }
  }
}
