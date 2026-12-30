import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import 'api_client.dart';

/// Jenis akun di aplikasi ini. Ditentukan dari `roles` saat sign in.
enum AppRole { mitra, pelanggan }

extension AppRoleInfo on AppRole {
  int get roleId => switch (this) {
    AppRole.mitra => ApiConfig.mitraRoleId,
    AppRole.pelanggan => ApiConfig.pelangganRoleId,
  };

  String get label => switch (this) {
    AppRole.mitra => 'Mitra',
    AppRole.pelanggan => 'Pelanggan',
  };
}

class AssignedRole {
  const AssignedRole({this.idUserAssignment, this.idUserRole, this.userRole});

  final int? idUserAssignment;
  final int? idUserRole;
  final String? userRole;

  factory AssignedRole.fromJson(Map<String, dynamic> j) => AssignedRole(
    idUserAssignment: asInt(j['id_user_assignment']),
    idUserRole: asInt(j['id_user_role']),
    userRole: j['user_role'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id_user_assignment': idUserAssignment,
    'id_user_role': idUserRole,
    'user_role': userRole,
  };
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    this.transmissionKey,
    this.accessTokenExpiresAt,
    this.refreshTokenExpiresAt,
    this.email,
    this.fullName,
    this.roles = const [],
    this.idUser,
    this.idMitra,
    this.idCustomer,
  });

  final String accessToken;
  final String refreshToken;
  final String? transmissionKey;
  final DateTime? accessTokenExpiresAt;
  final DateTime? refreshTokenExpiresAt;
  final String? email;
  final String? fullName;
  final List<AssignedRole> roles;

  /// Diisi setelah Cek Data Mitra (tidak ada di balasan login).
  final int? idUser;
  final int? idMitra;
  final int? idCustomer;

  /// Akun punya peran Mitra: dikenali dari ID peran Mitra atau namanya.
  bool get isMitra => _hasRole(ApiConfig.mitraRoleId, 'mitra');

  /// Akun punya peran Pelanggan (customer).
  bool get isPelanggan =>
      _hasRole(ApiConfig.pelangganRoleId, 'pelanggan') ||
      _hasRole(-1, 'customer');

  /// Alur yang dibuka setelah login. Mitra didahulukan bila akun punya
  /// kedua peran. `null` = bukan mitra maupun pelanggan.
  AppRole? get appRole => isMitra
      ? AppRole.mitra
      : isPelanggan
      ? AppRole.pelanggan
      : null;

  bool _hasRole(int id, String name) => roles.any(
    (r) =>
        r.idUserRole == id || (r.userRole ?? '').toLowerCase().contains(name),
  );

  bool get isAccessTokenExpired {
    final exp = accessTokenExpiresAt;
    if (exp == null) return false;
    // Anggap kedaluwarsa 30 detik lebih awal supaya tidak mepet.
    return DateTime.now().isAfter(exp.subtract(const Duration(seconds: 30)));
  }

  AuthSession copyWith({int? idUser, int? idMitra, int? idCustomer}) =>
      AuthSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        transmissionKey: transmissionKey,
        accessTokenExpiresAt: accessTokenExpiresAt,
        refreshTokenExpiresAt: refreshTokenExpiresAt,
        email: email,
        fullName: fullName,
        roles: roles,
        idUser: idUser ?? this.idUser,
        idMitra: idMitra ?? this.idMitra,
        idCustomer: idCustomer ?? this.idCustomer,
      );

  /// Gabungkan token baru (dari refresh) dengan profil lama.
  AuthSession withTokens(Map<String, dynamic> j) {
    final access = j['access_token'];
    if (access is! String) {
      throw const FormatException('Token tidak ada di balasan server');
    }
    return AuthSession(
      accessToken: access,
      refreshToken: (j['refresh_token'] as String?) ?? refreshToken,
      transmissionKey: (j['transmission_key'] as String?) ?? transmissionKey,
      accessTokenExpiresAt: _asDate(j['access_token_expires_at']),
      refreshTokenExpiresAt:
          _asDate(j['refresh_token_expires_at']) ?? refreshTokenExpiresAt,
      email: email,
      fullName: fullName,
      roles: roles,
      idUser: idUser,
      idMitra: idMitra,
      idCustomer: idCustomer,
    );
  }

  factory AuthSession.fromJson(Map<String, dynamic> j) {
    final access = j['access_token'];
    final refresh = j['refresh_token'];
    if (access is! String || refresh is! String) {
      throw const FormatException('Token tidak ada di balasan server');
    }
    return AuthSession(
      accessToken: access,
      refreshToken: refresh,
      transmissionKey: j['transmission_key'] as String?,
      accessTokenExpiresAt: _asDate(j['access_token_expires_at']),
      refreshTokenExpiresAt: _asDate(j['refresh_token_expires_at']),
      email: j['email'] as String?,
      fullName: j['full_name'] as String?,
      roles: [
        for (final r in (j['roles'] as List?) ?? const [])
          if (r is Map<String, dynamic>) AssignedRole.fromJson(r),
      ],
      idUser: asInt(j['id_user']),
      idMitra: asInt(j['id_mitra']),
      idCustomer: asInt(j['id_customer']),
    );
  }

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'transmission_key': transmissionKey,
    'access_token_expires_at': accessTokenExpiresAt?.toIso8601String(),
    'refresh_token_expires_at': refreshTokenExpiresAt?.toIso8601String(),
    'email': email,
    'full_name': fullName,
    'roles': roles.map((r) => r.toJson()).toList(),
    'id_user': idUser,
    'id_mitra': idMitra,
    'id_customer': idCustomer,
  };
}

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Sesi berakhir (refresh token ditolak). Sesi lokal sudah dihapus dan
/// [AuthService.onSessionExpired] sudah dipanggil untuk kembali ke login.
class SessionExpiredException extends AuthException {
  const SessionExpiredException()
    : super('Sesi Anda telah berakhir. Silakan masuk kembali.');
}

/// Autentikasi lewat API Inklusiva (`/api/v1/auth/*`) dan pintu tunggal
/// untuk semua permintaan ber-token ([authorized]).
class AuthService {
  AuthService({ApiClient? api}) : _api = api ?? ApiClient();

  static AuthService instance = AuthService();

  static const _storageKey = 'auth_session';

  final ApiClient _api;
  AuthSession? _session;
  AuthSession? get session => _session;

  /// Dipanggil saat refresh token gagal, mis. untuk membuka halaman login.
  void Function()? onSessionExpired;

  /// Muat sesi tersimpan saat aplikasi dibuka.
  Future<AuthSession?> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null) return null;
    try {
      _session = AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      await prefs.remove(_storageKey);
    }
    return _session;
  }

  /// Masuk sebagai mitra atau pelanggan. Akun tanpa salah satu peran itu
  /// ditolak dan tidak disimpan.
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    final AuthSession session;
    try {
      final json = await _api.post(
        '/api/v1/auth/signin',
        body: {'email': email.trim(), 'master_password': password},
      );
      session = AuthSession.fromJson(json);
    } on ApiException catch (e) {
      throw AuthException(switch (e.statusCode) {
        401 => 'Email atau kata sandi salah',
        _ => e.friendlyMessage,
      });
    } on FormatException {
      throw const AuthException('Balasan server tidak dikenali');
    }
    if (session.appRole == null) {
      throw const AuthException(
        'Akun ini bukan akun mitra atau pelanggan, jadi tidak bisa masuk '
        'di aplikasi ini.',
      );
    }
    await _save(session);
    return session;
  }

  /// Pendaftaran akun. id_user_role diisi aplikasi dari [role],
  /// bukan diketik pengguna.
  Future<void> signUp({
    required AppRole role,
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      await _api.post(
        '/api/v1/auth/signup',
        body: {
          'email': email.trim(),
          'full_name': fullName.trim(),
          'master_password': password,
          'id_user_role': role.roleId,
        },
      );
    } on ApiException catch (e) {
      throw AuthException(switch (e.statusCode) {
        409 => 'Email sudah terdaftar. Silakan masuk.',
        400 when (e.message ?? '').contains('id_user_role') =>
          'Pendaftaran sebagai ${role.label.toLowerCase()} belum bisa: '
              'server menolak ID peran ${role.roleId}. Hubungi admin.',
        400 => 'Data pendaftaran tidak valid. Periksa kembali isian Anda.',
        _ => e.friendlyMessage,
      });
    }
  }

  /// Access token yang masih berlaku; diperbarui otomatis bila kedaluwarsa.
  Future<String?> validAccessToken() async {
    final s = _session;
    if (s == null) return null;
    if (!s.isAccessTokenExpired) return s.accessToken;
    return (await refresh())?.accessToken;
  }

  /// Minta token baru. Mengembalikan `null` (dan keluar) bila refresh ditolak.
  Future<AuthSession?> refresh() async {
    final s = _session;
    if (s == null) return null;
    try {
      final json = await _api.post(
        '/api/v1/auth/refresh',
        body: {'refresh_token': s.refreshToken},
      );
      final updated = s.withTokens(json);
      await _save(updated);
      return updated;
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 400) {
        await signOut();
        return null;
      }
      throw AuthException(e.friendlyMessage);
    } on FormatException {
      throw const AuthException('Balasan server tidak dikenali');
    }
  }

  /// Cek ke server apakah token masih berlaku (dipakai saat splash).
  /// Token yang ditolak dicoba diperbarui sekali lewat refresh.
  Future<bool> checkToken() async {
    final token = await validAccessToken();
    if (token == null) return false;
    try {
      await _api.post('/api/v1/auth/check', accessToken: token);
      return true;
    } on ApiException catch (e) {
      if (e.statusCode != 401) throw AuthException(e.friendlyMessage);
    }
    return await refresh() != null;
  }

  /// Permintaan ber-token: memasang header `Authorization: Bearer`,
  /// dan saat 401 memperbarui token lalu mengulang sekali. Bila refresh
  /// juga gagal, sesi dihapus dan [SessionExpiredException] dilempar.
  /// Status lain dilempar apa adanya sebagai [ApiException].
  Future<Object?> authorized(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final token = await validAccessToken();
    if (token == null) throw await _expire();
    try {
      return await _api.send(
        method,
        path,
        query: query,
        body: body,
        accessToken: token,
      );
    } on ApiException catch (e) {
      if (e.statusCode != 401) rethrow;
    }

    final refreshed = await refresh();
    if (refreshed == null) throw await _expire();
    try {
      return await _api.send(
        method,
        path,
        query: query,
        body: body,
        accessToken: refreshed.accessToken,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 401) throw await _expire();
      rethrow;
    }
  }

  /// Simpan id_user, id mitra, dan id customer hasil pengecekan data.
  Future<void> saveIds({int? idUser, int? idMitra, int? idCustomer}) async {
    final s = _session;
    if (s == null) return;
    await _save(
      s.copyWith(idUser: idUser, idMitra: idMitra, idCustomer: idCustomer),
    );
  }

  /// Hapus seluruh data sesi di penyimpanan lokal.
  Future<void> signOut() async {
    _session = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  Future<SessionExpiredException> _expire() async {
    await signOut();
    onSessionExpired?.call();
    return const SessionExpiredException();
  }

  Future<void> _save(AuthSession session) async {
    _session = session;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(session.toJson()));
  }
}

DateTime? _asDate(Object? v) => v is String ? DateTime.tryParse(v) : null;

String? validateEmail(String? v) {
  final value = (v ?? '').trim();
  if (value.isEmpty) return 'Email wajib diisi';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
    return 'Format email tidak valid';
  }
  return null;
}

/// Pesan error yang ramah untuk ditampilkan dari exception apa pun.
String errorMessage(Object e) => switch (e) {
  AuthException() => e.message,
  ApiException() => e.friendlyMessage,
  _ => 'Terjadi kesalahan. Coba lagi.',
};
