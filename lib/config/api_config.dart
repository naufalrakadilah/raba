/// Konfigurasi API Inklusiva.
///
/// Default memakai server Inklusiva. Bisa diganti saat menjalankan, contoh:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
class ApiConfig {
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://inklusiva.id/api/go',
  );

  /// ID peran (dari dosen/asisten). 20 = Pelanggan, 21 = Mitra.
  static const pelangganRoleId = int.fromEnvironment(
    'PELANGGAN_ROLE_ID',
    defaultValue: 20,
  );

  static const mitraRoleId = int.fromEnvironment(
    'MITRA_ROLE_ID',
    defaultValue: 21,
  );

  static const timeout = Duration(seconds: 15);
}
