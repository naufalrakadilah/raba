import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:raba/main.dart';
import 'package:raba/services/api_client.dart';
import 'package:raba/services/auth_service.dart';
import 'package:raba/services/booking_service.dart';
import 'package:raba/services/customer_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// Server palsu: [customer] null = belum ada data pelanggan (404).
void _fakeServer({
  Map<String, dynamic>? customer,
  int roleId = 20,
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
          case '/api/v1/mitra' when req.method == 'GET':
            return _json(200, {
              'data': [
                {
                  'id': 1,
                  'id_user': 2,
                  'nama_lengkap': 'Siti Aminah',
                  'rating_rata_rata': 4.5,
                  'tarif_per_jam': 150000,
                  'jenis_kelamin': 'P',
                  'bio': 'Terapis pijat refleksi',
                  'latitude': '-6.210000',
                  'longitude': '106.816666',
                },
                {
                  'id': 2,
                  'id_user': 3,
                  'nama_lengkap': 'Arya',
                  'jenis_kelamin': 'L',
                },
              ],
            });
        }
        return _json(404, {});
      }),
    ),
  );
  AuthService.instance = auth;
  CustomerService.instance = CustomerService(auth: auth, useDummyMitra: false);
}

Future<void> _login(WidgetTester tester) async {
  // Ukuran HP, supaya seluruh beranda terbentuk.
  tester.view.physicalSize = const Size(480, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
  testWidgets('beranda muat di HP kecil dengan teks diperbesar', (
    tester,
  ) async {
    _fakeServer(
      customer: {
        'id': 3,
        'id_user': 12,
        'nama_lengkap': 'Zahran Akbar',
        'no_hp': '081234567890',
        'alamat_domisili': 'Jl. Melati Raya Blok C No. 12, Kebon Jeruk',
        'latitude': '-6.2',
        'longitude': '106.8',
      },
    );
    await _login(tester);
    tester.view.physicalSize = const Size(360, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    // Overflow otomatis menggagalkan tes.
    await tester.tap(find.text('Akun'));
    await tester.pumpAndSettle();
    expect(find.text('Keluar'), findsOneWidget);
  });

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
        'latitude': '-6.200000',
        'longitude': '106.816666',
      },
    );
    await _login(tester);

    expect(find.textContaining('Zahran Akbar'), findsOneWidget);
    expect(find.text('Jl. Melati No. 1'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsOneWidget);
    expect(find.text('4.5 dari 5'), findsOneWidget);
    expect(find.text('Rp150.000 per jam'), findsOneWidget);
    expect(find.text('1,1 km'), findsOneWidget);
    expect(find.text('Atur lokasi'), findsOneWidget);

    // Kartu Akun: nomor HP tersembunyi sampai diminta.
    await tester.tap(find.text('Akun'));
    await tester.pumpAndSettle();
    expect(find.text('Kode pelanggan CST00003'), findsOneWidget);
    expect(find.text('081234567890'), findsNothing);
    await tester.tap(find.byTooltip('Tampilkan nomor HP'));
    await tester.pumpAndSettle();
    expect(find.text('081234567890'), findsOneWidget);

    // Kartu mitra membuka profilnya.
    await tester.ensureVisible(find.text('Siti Aminah'));
    await tester.tap(find.text('Siti Aminah'));
    await tester.pumpAndSettle();
    expect(find.text('Terapis pijat refleksi'), findsOneWidget);
    expect(find.text('Pesan'), findsOneWidget);
    await tester.tapAt(const Offset(240, 20)); // di luar lembar
    await tester.pumpAndSettle();

    // Tab Mitra + saringan jenis kelamin.
    await tester.tap(find.text('Cari mitra'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih mitra pijat'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsOneWidget);
    await tester.ensureVisible(find.text('Laki-laki'));
    await tester.tap(find.text('Laki-laki'));
    await tester.pumpAndSettle();
    expect(find.text('Arya'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsNothing);

    // Halaman profil memeriksa ulang data ke server.
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Profil saya'));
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
    await tester.scrollUntilVisible(find.text('Keluar'), 200);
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
    // Nama & email terisi dari login.
    expect(find.text('Zahran'), findsOneWidget);
    expect(find.text('zahran@example.com'), findsOneWidget);

    // Tombol kembali tidak membawa ke halaman utama.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Lengkapi data pelanggan'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(2), '08123abc4567890');
    expect(find.text('081234567890'), findsOneWidget); // hanya angka
    await tester.ensureVisible(find.text('Laki-laki'));
    await tester.tap(find.text('Laki-laki'));
    // Tunggu notifikasi dari tombol kembali hilang; ia menutupi tombol.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await tester.ensureVisible(find.text('Simpan data'));
    await tester.tap(find.text('Simpan data'));
    await tester.pumpAndSettle();

    expect(log, contains('POST /api/v1/customer'));
    expect(find.text('Mitra untuk Anda'), findsOneWidget);
    // Lokasi belum ada: pelanggan diajak mengaturnya, jarak tidak ditebak.
    expect(find.text('Lokasi belum diatur'), findsOneWidget);
    expect(find.textContaining(' km'), findsNothing);
  });

  const customer = {
    'id': 3,
    'id_user': 12,
    'nama_lengkap': 'Zahran Akbar',
    'alamat_domisili': 'Jl. Melati No. 1',
  };

  testWidgets('booking: pesan -> ringkasan -> tersimpan -> batal', (
    tester,
  ) async {
    _fakeServer(customer: customer);
    await _login(tester);
    await tester.tap(find.text('Siti Aminah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pesan'));
    await tester.pumpAndSettle();

    // Jam wajib dipilih.
    await tester.tap(find.text('Lihat ringkasan'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih salah satu jam'), findsOneWidget);
    expect(find.text('Ringkasan pesanan'), findsNothing);

    await tester.tap(find.text('1,5 jam'));
    await tester.tap(find.text('Besok'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('14.00'));
    await tester.pumpAndSettle();
    expect(find.text('Rp225.000'), findsOneWidget);
    await tester.tap(find.text('Lihat ringkasan'));
    await tester.pumpAndSettle();
    expect(find.text('1,5 jam × Rp150.000 = Rp225.000'), findsOneWidget);
    await tester.tap(find.text('Pesan sekarang'));
    await tester.pumpAndSettle();

    expect(find.text('Pesanan saya'), findsOneWidget);
    expect(find.text('Menunggu konfirmasi'), findsOneWidget);
    expect(find.text('Siti Aminah, 1,5 jam'), findsOneWidget);
    final saved = (await BookingService.instance.list(12)).single;
    expect(saved.jadwal.hour, 14);
    expect(saved.alamat, 'Jl. Melati No. 1');

    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    expect(find.text('Pesanan berikutnya'), findsOneWidget);

    await tester.tap(find.text('Pesanan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan pesanan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, batalkan'));
    await tester.pumpAndSettle();
    expect(find.text('Dibatalkan'), findsOneWidget);
    expect(find.text('Batalkan pesanan'), findsNothing);
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    expect(find.text('Pesanan berikutnya'), findsNothing);
  });

  testWidgets('mitra tanpa tarif tidak bisa dipesan', (tester) async {
    _fakeServer(customer: customer);
    await _login(tester);
    await tester.tap(find.text('Arya'));
    await tester.pumpAndSettle();
    expect(find.text('Tarif belum diatur'), findsOneWidget);
    expect(find.text('Pesan'), findsNothing);
  });

  testWidgets('form pesanan muat di HP kecil dengan teks diperbesar', (
    tester,
  ) async {
    _fakeServer(customer: customer);
    await _login(tester);
    tester.view.physicalSize = const Size(360, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Siti Aminah'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siti Aminah'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pesan'));
    await tester.tap(find.text('Pesan'));
    await tester.pumpAndSettle();
    expect(find.text('Lihat ringkasan'), findsOneWidget);
  });

  testWidgets('akun mitra saja -> ditolak, tetap di login', (tester) async {
    final log = <String>[];
    _fakeServer(roleId: 21, log: log);
    await _login(tester);

    expect(find.textContaining('terdaftar sebagai mitra'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Daftar sebagai mitra'), findsNothing);
    expect(AuthService.instance.session, isNull);
    expect(log, ['POST /api/v1/auth/signin']);
  });
}
