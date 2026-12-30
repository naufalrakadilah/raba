import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:raba/main.dart';
import 'package:raba/services/api_client.dart';
import 'package:raba/services/auth_service.dart';
import 'package:raba/services/customer_service.dart';
import 'package:raba/services/mitra_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// Server palsu: [mitra] null = belum ada data mitra (404).
void _fakeServer({
  Map<String, dynamic>? mitra,
  Map<String, dynamic>? customer,
  int roleId = 21,
  List<String>? log,
}) {
  final auth = AuthService(
    api: ApiClient(
      baseUrl: 'http://api.test',
      rateLimitRetryDelay: Duration.zero,
      httpClient: MockClient((req) async {
        log?.add('${req.method} ${req.url.path}');
        switch (req.url.path) {
          case '/api/v1/auth/signin':
            return _json(200, {
              'access_token': 'acc',
              'refresh_token': 'ref',
              'email': 'zahran@example.com',
              'full_name': 'Zahran',
              'roles': [
                {
                  'id_user_role': roleId,
                  'user_role': roleId == 21 ? 'Mitra' : 'Pelanggan',
                },
              ],
            });
          case '/api/v1/users':
            return _json(200, [
              {'id': 12, 'email': 'zahran@example.com'},
            ]);
          case '/api/v1/customer/get-by-user-id':
            return customer == null ? _json(404, {}) : _json(200, customer);
          case '/api/v1/customer':
            return _json(201, {
              'id': 3,
              'id_user': 12,
              'kode_customer': 'CST00003',
              'nama_lengkap': 'Zahran',
              'no_hp': '081234567890',
            });
          case '/api/v1/mitra/get-by-user-id':
            return mitra == null ? _json(404, {}) : _json(200, mitra);
          case '/api/v1/mitra' when req.method == 'GET':
            return _json(200, {
              'data': [
                {
                  'id': 1,
                  'id_user': 2,
                  'nama_lengkap': 'Siti Aminah',
                  'rating_rata_rata': 4.5,
                  'tarif_per_jam': 150000,
                },
              ],
            });
          case '/api/v1/mitra':
            return _json(201, {
              'id': 7,
              'id_user': 12,
              'kode_mitra': 'MTR00007',
              'nama_lengkap': 'Zahran',
              'status_verifikasi': 'pending',
            });
        }
        return _json(404, {});
      }),
    ),
  );
  AuthService.instance = auth;
  MitraService.instance = MitraService(auth: auth);
  CustomerService.instance = CustomerService(auth: auth);
}

Future<void> _login(WidgetTester tester) async {
  await tester.pumpWidget(const RabaApp());
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byType(TextFormField).at(0),
    'zahran@example.com',
  );
  await tester.enterText(find.byType(TextFormField).at(1), 'zahran123');
  await tester.ensureVisible(find.text('Masuk'));
  await tester.tap(find.text('Masuk'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('tanpa sesi -> login, bisa pindah ke registrasi', (tester) async {
    _fakeServer();
    await tester.pumpWidget(const RabaApp());
    await tester.pumpAndSettle();
    expect(find.text('Masuk'), findsOneWidget);

    await tester.ensureVisible(find.text('Daftar sekarang'));
    await tester.tap(find.text('Daftar sekarang'));
    await tester.pumpAndSettle();
    expect(find.text('Daftar akun Raba.'), findsOneWidget);
  });

  testWidgets('pelanggan: data customer ada -> beranda + daftar mitra', (
    tester,
  ) async {
    _fakeServer(
      roleId: 20,
      customer: {
        'id': 3,
        'id_user': 12,
        'kode_customer': 'CST00003',
        'nama_lengkap': 'Zahran Akbar',
        'no_hp': '081234567890',
        'alamat_domisili': 'Jl. Melati No. 1',
        'total_pesanan_selesai': 2,
      },
    );
    await _login(tester);

    expect(find.textContaining('Zahran Akbar'), findsOneWidget);
    expect(find.text('Kode pelanggan: CST00003'), findsOneWidget);
    expect(find.text('081234567890'), findsOneWidget);
    expect(find.text('Jl. Melati No. 1'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsOneWidget);
    expect(find.text('4.5 dari 5'), findsOneWidget);
    expect(find.text('Rp150.000 per jam'), findsOneWidget);
    expect(find.text('Atur Lokasi Saya'), findsOneWidget);

    // Halaman profil memeriksa ulang data ke server.
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Profil saya'), findsOneWidget);
    expect(
      find.textContaining('Data lengkap dan tersimpan di server'),
      findsOneWidget,
    );
    expect(find.text('Bio'), findsOneWidget);
    expect(find.text('Belum diisi'), findsWidgets); // bio kosong
    await tester.scrollUntilVisible(find.text('Jl. Melati No. 1'), 200);
    expect(find.text('Jl. Melati No. 1'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk'), findsOneWidget);
    expect(AuthService.instance.session, isNull);
  });

  testWidgets('pelanggan: data belum ada -> lengkapi data -> beranda', (
    tester,
  ) async {
    final log = <String>[];
    _fakeServer(roleId: 20, log: log);
    await _login(tester);

    expect(find.text('Lengkapi data pelanggan'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Lengkapi data pelanggan'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(2), '081234567890');
    await tester.ensureVisible(find.text('Laki-laki'));
    await tester.tap(find.text('Laki-laki'));
    await tester.ensureVisible(find.text('Simpan data'));
    await tester.tap(find.text('Simpan data'));
    await tester.pumpAndSettle();

    expect(log, contains('POST /api/v1/customer'));
    expect(find.text('Kode pelanggan: CST00003'), findsOneWidget);
  });

  testWidgets('data mitra ada -> halaman utama, keluar -> login', (
    tester,
  ) async {
    _fakeServer(
      mitra: {
        'id': 7,
        'id_user': 12,
        'kode_mitra': 'MTR00007',
        'nama_lengkap': 'Zahran Akbar',
        'status_verifikasi': 'pending',
        'status_ketersediaan': 'tersedia',
        'rating_rata_rata': 4.8,
        'total_pesanan_selesai': 5,
      },
    );
    await _login(tester);

    expect(find.textContaining('Zahran Akbar'), findsOneWidget);
    expect(find.text('Kode mitra: MTR00007'), findsOneWidget);
    expect(find.textContaining('menunggu verifikasi admin'), findsOneWidget);
    expect(find.text('4.8 / 5'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Keluar'), 200);
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk'), findsOneWidget);
    expect(AuthService.instance.session, isNull);
  });

  testWidgets('data mitra belum ada -> form lengkapi data -> halaman utama', (
    tester,
  ) async {
    final log = <String>[];
    _fakeServer(log: log);
    await _login(tester);

    expect(find.text('Lengkapi data mitra'), findsOneWidget);
    // Nama & email terisi dari login.
    expect(find.text('Zahran'), findsOneWidget);
    expect(find.text('zahran@example.com'), findsOneWidget);

    // Tombol kembali tidak membawa ke halaman utama.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Lengkapi data mitra'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(2), '08123abc4567890');
    expect(find.text('081234567890'), findsOneWidget); // hanya angka
    await tester.ensureVisible(find.text('Perempuan'));
    await tester.tap(find.text('Perempuan'));
    await tester.ensureVisible(find.text('Simpan data'));
    await tester.tap(find.text('Simpan data'));
    await tester.pumpAndSettle();

    expect(log, contains('POST /api/v1/mitra'));
    expect(find.text('Kode mitra: MTR00007'), findsOneWidget);
  });
}
