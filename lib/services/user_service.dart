import 'api_client.dart';
import 'auth_service.dart';

/// Kolom form profil yang bisa bentrok di server (409).
enum ProfileField { email, noHp }

/// 409 saat membuat data mitra/customer: email atau no HP sudah dipakai.
class ProfileConflictException extends AuthException {
  const ProfileConflictException(super.message, this.fields);

  /// Kolom yang perlu ditandai error di form.
  final Set<ProfileField> fields;

  /// Tebak kolom yang bentrok dari pesan server.
  factory ProfileConflictException.fromMessage(String? message) {
    final m = (message ?? '').toLowerCase();
    final fields = <ProfileField>{
      if (m.contains('email')) ProfileField.email,
      if (m.contains('hp') || m.contains('phone') || m.contains('telepon'))
        ProfileField.noHp,
    };
    return ProfileConflictException(switch (fields.length) {
      1 when fields.first == ProfileField.email => 'Email sudah dipakai',
      1 => 'Nomor HP sudah dipakai',
      _ => 'Email atau nomor HP sudah dipakai',
    }, fields.isEmpty ? ProfileField.values.toSet() : fields);
  }
}

/// `GET /api/v1/users`: cari id user milik akun yang sedang login.
class UserService {
  UserService({AuthService? auth}) : _auth = auth ?? AuthService.instance;

  final AuthService _auth;

  /// id user akun yang login: dari sesi bila sudah pernah dicari,
  /// selain itu dicari lewat email lalu disimpan.
  Future<int> currentUserId() async {
    final session = _auth.session;
    final email = session?.email;
    if (session == null || email == null) {
      throw const SessionExpiredException();
    }
    final cached = session.idUser;
    if (cached != null) return cached;
    final id = await findUserId(email);
    await _auth.saveIds(idUser: id);
    return id;
  }

  /// Login tidak mengembalikan id user, jadi cari lewat `Search=<email>`.
  /// Hasil pencarian bisa berisi email yang mirip, maka hanya data yang
  /// email-nya sama persis yang diambil.
  Future<int> findUserId(String email) async {
    final target = email.trim().toLowerCase();
    final res = await _auth.authorized(
      'GET',
      '/api/v1/users',
      query: {'Search': email.trim()},
    );
    for (final u in extractList(res)) {
      final e = (u['email'] as String?)?.trim().toLowerCase();
      final id = asInt(u['id']) ?? asInt(u['id_user']);
      if (e == target && id != null) return id;
    }
    throw const AuthException(
      'Akun Anda tidak ditemukan di server. Hubungi admin.',
    );
  }
}
