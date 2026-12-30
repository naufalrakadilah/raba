import 'package:geolocator/geolocator.dart';

class LocationException implements Exception {
  const LocationException(this.message, {this.settings});

  final String message;

  /// Pengaturan yang bisa dibuka pengguna untuk memperbaiki masalah.
  final LocationSettingsTarget? settings;
}

enum LocationSettingsTarget { app, location }

/// Ambil koordinat GPS perangkat beserta izin lokasinya.
class LocationService {
  const LocationService();

  Future<({String latitude, String longitude})> currentCoordinates() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException(
        'GPS di perangkat Anda mati. Nyalakan lokasi lalu coba lagi.',
        settings: LocationSettingsTarget.location,
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationException(
        'Izin lokasi ditolak. Lokasi dibutuhkan agar pelanggan di sekitar '
        'dapat menemukan Anda.',
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(
        'Izin lokasi diblokir. Buka pengaturan aplikasi dan izinkan akses '
        'lokasi.',
        settings: LocationSettingsTarget.app,
      );
    }

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    // Format string maks. 20 karakter, mis. "-6.200000".
    return (
      latitude: pos.latitude.toStringAsFixed(6),
      longitude: pos.longitude.toStringAsFixed(6),
    );
  }

  Future<void> openSettings(LocationSettingsTarget target) => switch (target) {
    LocationSettingsTarget.app => Geolocator.openAppSettings(),
    LocationSettingsTarget.location => Geolocator.openLocationSettings(),
  };
}
