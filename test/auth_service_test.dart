import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:raba/services/api_client.dart';
import 'package:raba/services/auth_service.dart';
import 'package:raba/services/customer_service.dart';
import 'package:raba/services/mitra_service.dart';
import 'package:raba/services/user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

AuthService _service(
  Future<http.Response> Function(http.Request req) handler,
) => AuthService(
  api: ApiClient(
    httpClient: MockClient(handler),
    baseUrl: 'http://api.test',
    rateLimitRetryDelay: Duration.zero,
  ),
);

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _signInBody({int roleId = 21, String role = 'Mitra'}) => {
  'access_token': 'acc',
  'refresh_token': 'ref',
  'access_token_expires_at': DateTime.now()
      .add(const Duration(hours: 1))
      .toIso8601String(),
  'email': 'siti@example.com',
  'full_name': 'Siti Aminah',
  'roles': [
    {'id_user_assignment': 1, 'id_user_role': roleId, 'user_role': role},
  ],
};

Map<String, dynamic> _mitraJson() => {
  'id': 7,
  'id_user': 12,
  'kode_mitra': 'MTR00007',
  'nama_lengkap': 'Siti Aminah',
  'status_verifikasi': 'pending',
  'status_ketersediaan': 'tersedia',
  'rating_rata_rata': 4.5,
  'total_pesanan_selesai': 3,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('auth', () {
    test('signin mengirim email & master_password', () async {
      late http.Request sent;
      final auth = _service((req) async {
        sent = req;
        return _json(200, _signInBody());
      });

      final s = await auth.signIn(email: ' siti@x.com ', password: 'p');

      expect(sent.url.toString(), 'http://api.test/api/v1/auth/signin');
      expect(jsonDecode(sent.body), {
        'email': 'siti@x.com',
        'master_password': 'p',
      });
      expect(s.isMitra, isTrue);
      expect(auth.session, isNotNull);
    });

    test('akun pelanggan (20) diterima dengan alur pelanggan', () async {
      final auth = _service(
        (_) async => _json(200, _signInBody(roleId: 20, role: 'Pelanggan')),
      );
      final s = await auth.signIn(email: 'a@b.co', password: 'x');
      expect(s.appRole, AppRole.pelanggan);
      expect(s.isMitra, isFalse);
    });

    test('akun selain mitra/pelanggan ditolak, sesi tidak disimpan', () async {
      final auth = _service(
        (_) async => _json(200, _signInBody(roleId: 1, role: 'Admin')),
      );
      await expectLater(
        auth.signIn(email: 'a@b.co', password: 'x'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('bukan akun mitra atau pelanggan'),
          ),
        ),
      );
      expect(auth.session, isNull);
      expect(
        await _service((_) async => _json(500, {})).restoreSession(),
        isNull,
      );
    });

    test('signup pelanggan mengirim id_user_role 20', () async {
      late Map<String, dynamic> body;
      final auth = _service((req) async {
        body = jsonDecode(req.body) as Map<String, dynamic>;
        return _json(201, {});
      });
      await auth.signUp(
        role: AppRole.pelanggan,
        fullName: 'Budi Santoso',
        email: 'budi@example.com',
        password: 'password123',
      );
      expect(body['id_user_role'], 20);
    });

    test('peran mitra dikenali dari ID 21 walau namanya lain', () async {
      final auth = _service(
        (_) async => _json(200, _signInBody(roleId: 21, role: 'Partner')),
      );
      final s = await auth.signIn(email: 'a@b.co', password: 'x');
      expect(s.isMitra, isTrue);
    });

    test('signup selalu mengirim peran mitra (21)', () async {
      late Map<String, dynamic> body;
      final auth = _service((req) async {
        body = jsonDecode(req.body) as Map<String, dynamic>;
        return _json(201, {'message': 'user created'});
      });
      await auth.signUp(
        role: AppRole.mitra,
        fullName: 'Siti',
        email: 'siti@x.com',
        password: 'password123',
      );
      expect(body, {
        'email': 'siti@x.com',
        'full_name': 'Siti',
        'master_password': 'password123',
        'id_user_role': 21,
      });
    });

    test('signup 409 -> email sudah terdaftar', () async {
      final auth = _service((_) async => _json(409, {}));
      expect(
        () => auth.signUp(
          role: AppRole.mitra,
          fullName: 'B',
          email: 'b@x.com',
          password: 'p',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Email sudah terdaftar'),
          ),
        ),
      );
    });

    test('signin 401 -> pesan salah email/kata sandi', () async {
      final auth = _service((_) async => _json(401, {'error': 'invalid'}));
      expect(
        () => auth.signIn(email: 'a@b.co', password: 'x'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Email atau kata sandi salah',
          ),
        ),
      );
    });

    test('base URL dengan path (/api/go) tetap dipakai', () async {
      late Uri url;
      final auth = AuthService(
        api: ApiClient(
          httpClient: MockClient((req) async {
            url = req.url;
            return _json(201, {});
          }),
          baseUrl: 'https://inklusiva.id/api/go',
        ),
      );
      await auth.signUp(
        role: AppRole.mitra,
        fullName: 'A',
        email: 'a@b.co',
        password: 'p',
      );
      expect(url.toString(), 'https://inklusiva.id/api/go/api/v1/auth/signup');
    });

    test('429 diulang otomatis lalu berhasil', () async {
      var calls = 0;
      final auth = _service((_) async {
        calls++;
        return calls == 1
            ? http.Response('You have reached maximum request limit.', 429)
            : _json(200, _signInBody());
      });
      await auth.signIn(email: 'a@b.co', password: 'x');
      expect(calls, 2);
    });

    test('gagal koneksi -> pesan tidak dapat terhubung', () async {
      final auth = _service((_) async => throw http.ClientException('down'));
      expect(
        () => auth.signIn(email: 'a@b.co', password: 'x'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Tidak dapat terhubung'),
          ),
        ),
      );
    });
  });

  group('authorized (Bearer & 401)', () {
    test('memasang header Bearer', () async {
      String? header;
      final auth = _service((req) async {
        if (req.url.path.endsWith('/signin')) return _json(200, _signInBody());
        header = req.headers['Authorization'];
        return _json(200, {});
      });
      await auth.signIn(email: 'a@b.co', password: 'x');
      await auth.authorized('GET', '/api/v1/users');
      expect(header, 'Bearer acc');
    });

    test('401 -> refresh -> request diulang dengan token baru', () async {
      final tokens = <String?>[];
      final auth = _service((req) async {
        final path = req.url.path;
        if (path.endsWith('/signin')) return _json(200, _signInBody());
        if (path.endsWith('/refresh')) {
          expect(jsonDecode(req.body), {'refresh_token': 'ref'});
          return _json(200, {'access_token': 'acc2', 'refresh_token': 'ref2'});
        }
        tokens.add(req.headers['Authorization']);
        return tokens.length == 1 ? _json(401, {}) : _json(200, {'ok': true});
      });
      await auth.signIn(email: 'a@b.co', password: 'x');
      final res = await auth.authorized('GET', '/api/v1/users');
      expect(res, {'ok': true});
      expect(tokens, ['Bearer acc', 'Bearer acc2']);
      expect(auth.session?.refreshToken, 'ref2');
    });

    test('refresh juga 401 -> sesi dihapus & onSessionExpired', () async {
      var expired = false;
      final auth = _service((req) async {
        if (req.url.path.endsWith('/signin')) return _json(200, _signInBody());
        return _json(401, {});
      })..onSessionExpired = () => expired = true;
      await auth.signIn(email: 'a@b.co', password: 'x');
      await expectLater(
        auth.authorized('GET', '/api/v1/users'),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(expired, isTrue);
      expect(auth.session, isNull);
    });

    test('checkToken: /auth/check 200 -> valid', () async {
      final auth = _service((req) async {
        if (req.url.path.endsWith('/signin')) return _json(200, _signInBody());
        expect(req.url.path, '/api/v1/auth/check');
        expect(req.headers['Authorization'], 'Bearer acc');
        return _json(200, {});
      });
      await auth.signIn(email: 'a@b.co', password: 'x');
      expect(await auth.checkToken(), isTrue);
    });
  });

  group('mitra', () {
    Future<(AuthService, MitraService)> setup(
      Future<http.Response> Function(http.Request req) handler,
    ) async {
      final auth = _service((req) async {
        if (req.url.path.endsWith('/signin')) return _json(200, _signInBody());
        return handler(req);
      });
      await auth.signIn(email: 'siti@example.com', password: 'x');
      return (auth, MitraService(auth: auth));
    }

    test('id user diambil dari email yang sama persis', () async {
      final (auth, _) = await setup((req) async {
        expect(req.url.queryParameters['Search'], 'siti@example.com');
        return _json(200, {
          'data': [
            {'id': 3, 'email': 'siti@example.com.au'},
            {'id': 12, 'email': 'Siti@Example.com'},
            {'id': 5, 'email': 'xsiti@example.com'},
          ],
        });
      });
      expect(await UserService(auth: auth).findUserId('siti@example.com'), 12);
    });

    test('cek data: 404 -> belum ada, id_user tersimpan', () async {
      final (auth, mitra) = await setup((req) async {
        if (req.url.path == '/api/v1/users') {
          return _json(200, [
            {'id': 12, 'email': 'siti@example.com'},
          ]);
        }
        expect(req.url.path, '/api/v1/mitra/get-by-user-id');
        expect(req.url.queryParameters['id_user'], '12');
        return _json(404, {'message': 'data mitra tidak ditemukan'});
      });
      final r = await mitra.check();
      expect(r.idUser, 12);
      expect(r.mitra, isNull);
      expect(auth.session?.idUser, 12);
    });

    test('cek data: 200 -> data mitra & id mitra tersimpan', () async {
      final (auth, mitra) = await setup((req) async {
        if (req.url.path == '/api/v1/users') {
          return _json(200, [
            {'id': 12, 'email': 'siti@example.com'},
          ]);
        }
        return _json(200, _mitraJson());
      });
      final r = await mitra.check();
      expect(r.mitra?.kodeMitra, 'MTR00007');
      expect(r.mitra?.isPending, isTrue);
      expect(auth.session?.idMitra, 7);
    });

    test('lengkapi data 409 no HP -> error di kolom no HP', () async {
      final (_, mitra) = await setup(
        (_) async => _json(409, {'message': 'no_hp already exists'}),
      );
      await expectLater(
        mitra.create(
          idUser: 12,
          namaLengkap: 'Siti',
          email: 'siti@example.com',
          noHp: '081234567890',
          jenisKelamin: 'P',
        ),
        throwsA(
          isA<ProfileConflictException>().having((e) => e.fields, 'fields', {
            ProfileField.noHp,
          }),
        ),
      );
    });

    test('lengkapi data 201 mengirim body sesuai dokumentasi', () async {
      late Map<String, dynamic> body;
      final (_, mitra) = await setup((req) async {
        body = jsonDecode(req.body) as Map<String, dynamic>;
        return _json(201, _mitraJson());
      });
      await mitra.create(
        idUser: 12,
        namaLengkap: ' Siti Aminah ',
        email: 'siti@example.com',
        noHp: '081234567890',
        jenisKelamin: 'P',
        bio: '',
        alamatDomisili: 'Jl. Melati No. 1',
      );
      expect(body, {
        'id_user': 12,
        'nama_lengkap': 'Siti Aminah',
        'email': 'siti@example.com',
        'no_hp': '081234567890',
        'jenis_kelamin': 'P',
        'alamat_domisili': 'Jl. Melati No. 1',
      });
    });

    test('update lokasi: PUT dengan body lengkap', () async {
      late http.Request sent;
      final (_, mitra) = await setup((req) async {
        sent = req;
        return _json(200, {
          ..._mitraJson(),
          'latitude': '-6.200000',
          'longitude': '106.816666',
        });
      });
      final m = await mitra.updateLocation(
        idUser: 12,
        latitude: '-6.200000',
        longitude: '106.816666',
        alamatDomisili: 'Jl. Melati No. 1',
      );
      expect(sent.method, 'PUT');
      expect(sent.url.path, '/api/v1/mitra/update-lat-long');
      expect(jsonDecode(sent.body), {
        'id_user': 12,
        'latitude': '-6.200000',
        'longitude': '106.816666',
        'alamat_domisili': 'Jl. Melati No. 1',
      });
      expect(m?.hasLocation, isTrue);
    });

    test('update lokasi 404 -> pesan data mitra belum ada', () async {
      final (_, mitra) = await setup((_) async => _json(404, {}));
      expect(
        () => mitra.updateLocation(
          idUser: 12,
          latitude: '0',
          longitude: '0',
          alamatDomisili: 'x',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('belum ada'),
          ),
        ),
      );
    });
  });

  group('customer (Modul 2)', () {
    Future<(AuthService, CustomerService)> setup(
      Future<http.Response> Function(http.Request req) handler,
    ) async {
      final auth = _service((req) async {
        if (req.url.path.endsWith('/signin')) {
          return _json(200, {
            ..._signInBody(roleId: 20, role: 'Pelanggan'),
            'email': 'budi@example.com',
          });
        }
        if (req.url.path == '/api/v1/users') {
          return _json(200, {
            'data': [
              {'id': 15, 'email': 'budi@example.com'},
            ],
          });
        }
        return handler(req);
      });
      await auth.signIn(email: 'budi@example.com', password: 'x');
      return (auth, CustomerService(auth: auth));
    }

    test('cek data: 404 -> belum ada', () async {
      final (auth, customer) = await setup((req) async {
        expect(req.url.path, '/api/v1/customer/get-by-user-id');
        expect(req.url.queryParameters['id_user'], '15');
        expect(req.headers['Authorization'], 'Bearer acc');
        return _json(404, {'message': 'data customer tidak ditemukan'});
      });
      final r = await customer.check();
      expect(r.idUser, 15);
      expect(r.customer, isNull);
      expect(auth.session?.idUser, 15);
    });

    test('cek data: 200 -> data customer & id customer tersimpan', () async {
      final (auth, customer) = await setup(
        (_) async => _json(200, {
          'id': 3,
          'id_user': 15,
          'kode_customer': 'CST00003',
          'nama_lengkap': 'Budi Santoso',
          'no_hp': '081234567890',
          'total_pesanan_selesai': 2,
        }),
      );
      final r = await customer.check();
      expect(r.customer?.kodeCustomer, 'CST00003');
      expect(auth.session?.idCustomer, 3);
    });

    test('lengkapi data pelanggan: body sesuai dokumentasi', () async {
      late http.Request sent;
      final (_, customer) = await setup((req) async {
        sent = req;
        return _json(201, {'id': 3, 'id_user': 15});
      });
      await customer.create(
        idUser: 15,
        namaLengkap: 'Budi Santoso',
        email: 'budi@example.com',
        noHp: '081234567890',
        jenisKelamin: 'L',
        bio: 'Butuh pijat untuk nyeri punggung',
        alamatDomisili: 'Jl. Melati No. 1',
      );
      expect(sent.method, 'POST');
      expect(sent.url.path, '/api/v1/customer');
      expect(jsonDecode(sent.body), {
        'id_user': 15,
        'nama_lengkap': 'Budi Santoso',
        'email': 'budi@example.com',
        'no_hp': '081234567890',
        'jenis_kelamin': 'L',
        'bio': 'Butuh pijat untuk nyeri punggung',
        'alamat_domisili': 'Jl. Melati No. 1',
      });
    });

    test('lengkapi data pelanggan 409 email -> kolom email', () async {
      final (_, customer) = await setup(
        (_) async => _json(409, {'message': 'email already used'}),
      );
      await expectLater(
        customer.create(
          idUser: 15,
          namaLengkap: 'B',
          email: 'budi@example.com',
          noHp: '0812345678',
          jenisKelamin: 'L',
        ),
        throwsA(
          isA<ProfileConflictException>().having((e) => e.fields, 'fields', {
            ProfileField.email,
          }),
        ),
      );
    });

    test('atur lokasi: PUT update-lat-long dengan body lengkap', () async {
      late http.Request sent;
      final (_, customer) = await setup((req) async {
        sent = req;
        return _json(200, {
          'id': 3,
          'id_user': 15,
          'latitude': '-6.200000',
          'longitude': '106.816666',
          'alamat_domisili': 'Jl. Melati No. 1',
        });
      });
      final c = await customer.updateLocation(
        idUser: 15,
        latitude: '-6.200000',
        longitude: '106.816666',
        alamatDomisili: ' Jl. Melati No. 1 ',
      );
      expect(sent.method, 'PUT');
      expect(sent.url.path, '/api/v1/customer/update-lat-long');
      expect(jsonDecode(sent.body), {
        'id_user': 15,
        'latitude': '-6.200000',
        'longitude': '106.816666',
        'alamat_domisili': 'Jl. Melati No. 1',
      });
      expect(c?.hasLocation, isTrue);
    });

    test('atur lokasi: 200 tanpa data -> ambil ulang customer', () async {
      final calls = <String>[];
      final (_, customer) = await setup((req) async {
        calls.add('${req.method} ${req.url.path}');
        if (req.method == 'PUT') return _json(200, {'message': 'ok'});
        return _json(200, {'id': 3, 'id_user': 15, 'latitude': '1'});
      });
      final c = await customer.updateLocation(
        idUser: 15,
        latitude: '1',
        longitude: '2',
        alamatDomisili: 'x',
      );
      expect(calls.last, 'GET /api/v1/customer/get-by-user-id');
      expect(c?.latitude, '1');
    });

    test('atur lokasi: 404 / 400 -> pesan jelas', () async {
      for (final (code, text) in [(404, 'belum ada'), (400, 'tidak valid')]) {
        final (_, customer) = await setup((_) async => _json(code, {}));
        await expectLater(
          customer.updateLocation(
            idUser: 15,
            latitude: '1',
            longitude: '2',
            alamatDomisili: 'x',
          ),
          throwsA(
            isA<AuthException>().having(
              (e) => e.message,
              'message',
              contains(text),
            ),
          ),
        );
      }
    });

    test('daftar mitra memakai Limit & Offset', () async {
      late Uri url;
      final (_, customer) = await setup((req) async {
        url = req.url;
        return _json(200, {
          'data': [
            {
              'id': 1,
              'id_user': 2,
              'nama_lengkap': 'Siti',
              'rating_rata_rata': 4.5,
              'tarif_per_jam': 150000,
            },
            {'nama_lengkap': 'tanpa id'},
          ],
          'filtered_data': 7,
          'total_data': 7,
        });
      });
      final page = await customer.listMitra(limit: 2, offset: 4);
      expect(url.path, '/api/v1/mitra');
      expect(url.queryParameters, {'Limit': '2', 'Offset': '4'});
      expect(page.items.single.tarifPerJam, 150000);
      expect(page.hasMore, isTrue); // 4 + 2 < 7

      final last = await customer.listMitra(limit: 2, offset: 5);
      expect(last.hasMore, isFalse); // 5 + 2 = 7
    });
  });
}
