import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/booking.dart';
import 'auth_service.dart' show AuthException;

/// Pesanan DUMMY: hanya disimpan di perangkat dan tidak sampai ke mitra,
/// karena API Inklusiva belum punya endpoint pemesanan. Bila sudah ada,
/// ganti isi [list], [create], dan [cancel] dengan panggilan API.
class BookingService {
  BookingService();

  static BookingService instance = BookingService();

  /// Dipisah per akun supaya pesanan tidak tercampur di perangkat bersama.
  static String _key(int idUser) => 'dummy_bookings_$idUser';

  Future<List<Booking>> list(int idUser) async {
    final prefs = await SharedPreferences.getInstance();
    final items = <Booking>[];
    for (final raw in prefs.getStringList(_key(idUser)) ?? const <String>[]) {
      try {
        items.add(Booking.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } on Object {
        // Lewati data rusak / format lama.
      }
    }
    return items;
  }

  Future<Booking> create(Booking booking) async {
    if (!booking.jadwal.isAfter(DateTime.now())) {
      throw const AuthException('Jam ini sudah lewat. Pilih jam lain.');
    }
    await _save(booking.idUser, [...await list(booking.idUser), booking]);
    return booking;
  }

  Future<void> cancel(Booking booking) async {
    final items = await list(booking.idUser);
    final i = items.indexWhere((b) => b.id == booking.id);
    if (i < 0 || !items[i].canCancel(DateTime.now())) {
      throw const AuthException('Pesanan ini tidak bisa dibatalkan lagi.');
    }
    items[i] = items[i].withStatus(BookingStatus.dibatalkan);
    await _save(booking.idUser, items);
  }

  Future<void> _save(int idUser, List<Booking> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key(idUser), [
      for (final b in items) jsonEncode(b.toJson()),
    ]);
  }
}
