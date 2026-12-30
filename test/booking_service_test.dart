import 'package:flutter_test/flutter_test.dart';
import 'package:raba/models/booking.dart';
import 'package:raba/services/auth_service.dart' show AuthException;
import 'package:raba/services/booking_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Booking _booking({
  String id = 'a',
  int idUser = 12,
  Duration from = const Duration(days: 1),
  BookingStatus status = BookingStatus.menunggu,
}) => Booking(
  id: id,
  idUser: idUser,
  idMitra: 1,
  namaMitra: 'Siti',
  tarifPerJam: 115000,
  durasiMenit: 90,
  jadwal: DateTime.now().add(from),
  alamat: 'Jl. Melati No. 1',
  status: status,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final service = BookingService();

  test('total dihitung dari durasi', () {
    expect(_booking().total, 172500);
  });

  test('tersimpan utuh dan terpisah per akun', () async {
    final b = _booking();
    await service.create(b);
    await service.create(_booking(id: 'b', idUser: 99));
    final saved = (await service.list(12)).single;
    expect(saved.toJson(), b.toJson());
    expect(saved.jadwal, b.jadwal);
  });

  test('jadwal yang sudah lewat ditolak', () async {
    await expectLater(
      service.create(_booking(from: const Duration(minutes: -1))),
      throwsA(isA<AuthException>()),
    );
    expect(await service.list(12), isEmpty);
  });

  test('hanya pesanan yang menunggu bisa dibatalkan', () async {
    await service.create(_booking());
    await service.create(_booking(id: 'b', status: BookingStatus.diterima));
    await service.cancel(_booking());
    await expectLater(
      service.cancel(_booking(id: 'b')),
      throwsA(isA<AuthException>()),
    );
    expect((await service.list(12)).map((b) => b.status), [
      BookingStatus.dibatalkan,
      BookingStatus.diterima,
    ]);
  });

  test('pesanan menunggu yang lewat jadwal tidak aktif', () {
    final b = _booking(from: const Duration(hours: -3));
    expect(b.isActive(DateTime.now()), isFalse);
    expect(b.statusLabel(DateTime.now()), 'Jadwal terlewat');
  });
}
