import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  /// `null` berarti gagal terhubung (tidak ada balasan dari server).
  final int? statusCode;
  final String? message;

  /// Pesan umum yang aman ditampilkan ke pengguna.
  String get friendlyMessage {
    final code = statusCode;
    if (code == null) {
      return 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.';
    }
    if (code == 429) {
      // Server membatasi 1 permintaan per detik.
      return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.';
    }
    if (code >= 500) return 'Server sedang bermasalah. Coba lagi nanti.';
    return message ?? 'Terjadi kesalahan ($code)';
  }

  @override
  String toString() => 'ApiException($statusCode, $message)';
}

/// Pembungkus HTTP sederhana untuk API Inklusiva (JSON in, JSON out).
///
/// Tidak tahu soal token: header Authorization dan penanganan 401
/// diurus oleh `AuthService.authorized`.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    String? baseUrl,
    this.rateLimitRetryDelay = const Duration(milliseconds: 1200),
  }) : _http = httpClient ?? http.Client(),
       _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _http;
  final String _baseUrl;

  /// Server Inklusiva membatasi 1 permintaan/detik per IP dan membalas 429.
  /// Permintaan yang kena 429 ditolak sebelum diproses, jadi aman diulang.
  final Duration rateLimitRetryDelay;
  static const _maxRateLimitRetries = 3;

  /// Gabungkan base URL + path tanpa membuang path milik base URL
  /// (mis. `https://inklusiva.id/api/go` + `/api/v1/auth/signup`).
  Uri _uri(String path, Map<String, String>? query) {
    final base = _baseUrl.endsWith('/')
        ? _baseUrl.substring(0, _baseUrl.length - 1)
        : _baseUrl;
    final uri = Uri.parse('$base${path.startsWith('/') ? path : '/$path'}');
    return query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);
  }

  /// Kirim permintaan dan kembalikan JSON hasil decode (Map, List, atau
  /// `null` bila body kosong). Status selain 2xx dilempar sebagai
  /// [ApiException].
  Future<Object?> send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? accessToken,
  }) async {
    var res = await _send(method, path, query, body, accessToken);
    for (var i = 0; res.statusCode == 429 && i < _maxRateLimitRetries; i++) {
      await Future<void>.delayed(rateLimitRetryDelay);
      res = await _send(method, path, query, body, accessToken);
    }

    final decoded = _decode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    throw ApiException(res.statusCode, _errorMessage(decoded));
  }

  /// POST yang hasilnya berupa objek (dipakai endpoint auth).
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? accessToken,
  }) async =>
      unwrapMap(await send('POST', path, body: body, accessToken: accessToken));

  Future<http.Response> _send(
    String method,
    String path,
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? accessToken,
  ) async {
    final req = http.Request(method, _uri(path, query))
      ..headers.addAll({
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
        if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      });
    if (body != null) req.body = jsonEncode(body);
    try {
      final streamed = await _http.send(req).timeout(ApiConfig.timeout);
      return await http.Response.fromStream(streamed)
          .timeout(ApiConfig.timeout);
    } on TimeoutException {
      throw const ApiException(null, null);
    } on http.ClientException {
      throw const ApiException(null, null);
    }
  }

  static Object? _decode(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  static String? _errorMessage(Object? json) {
    if (json is! Map) return null;
    for (final key in ['message', 'error', 'detail']) {
      final v = json[key];
      if (v is String && v.isNotEmpty) return v;
    }
    return null;
  }
}

/// Ambil objek dari balasan. Beberapa backend membungkusnya di dalam "data".
Map<String, dynamic> unwrapMap(Object? json) {
  if (json is! Map<String, dynamic>) return {};
  final data = json['data'];
  return data is Map<String, dynamic> ? data : json;
}

/// Ambil daftar dari balasan endpoint list. Bentuknya tidak dijabarkan di
/// dokumentasi, jadi coba beberapa pola umum: `[...]`, `{"data": [...]}`,
/// `{"data": {"items": [...]}}`, dst.
List<Map<String, dynamic>> extractList(Object? json, [int depth = 0]) {
  if (json is List) return json.whereType<Map<String, dynamic>>().toList();
  if (json is! Map<String, dynamic> || depth > 2) return const [];
  for (final key in ['data', 'items', 'rows', 'results', 'list', 'users']) {
    if (json.containsKey(key)) {
      final found = extractList(json[key], depth + 1);
      if (found.isNotEmpty) return found;
    }
  }
  return const [];
}

int? asInt(Object? v) => switch (v) {
  int() => v,
  num() => v.toInt(),
  String() => int.tryParse(v),
  _ => null,
};

double? asDouble(Object? v) => switch (v) {
  num() => v.toDouble(),
  String() => double.tryParse(v),
  _ => null,
};
