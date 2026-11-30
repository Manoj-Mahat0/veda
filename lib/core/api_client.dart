import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'prefs.dart';

class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  String? _token;

  Future<void> loadToken() async {
    _token = await VedaPrefs.instance.getToken();
  }

  Future<void> setToken(String? token) async {
    _token = token;
    await VedaPrefs.instance.setToken(token);
  }

  bool get isLoggedIn => _token != null && _token!.isNotEmpty;

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.parse('${AppConfig.apiBaseUrl}$path').replace(queryParameters: query);
  }

  Map<String, String> _headers({bool json = true}) {
    final headers = <String, String>{};
    if (json) headers['Content-Type'] = 'application/json';
    if (_token != null) headers['Authorization'] = 'Bearer $_token';
    return headers;
  }

  Future<Map<String, dynamic>> postJson(String path, Map<String, dynamic> body) async {
    final res = await http.post(_uri(path), headers: _headers(), body: jsonEncode(body));
    return _decode(res);
  }

  Future<Map<String, dynamic>> patchJson(String path, Map<String, dynamic> body) async {
    final res = await http.patch(_uri(path), headers: _headers(), body: jsonEncode(body));
    return _decode(res);
  }

  Future<Map<String, dynamic>> getJson(String path, [Map<String, String>? query]) async {
    final res = await http.get(_uri(path, query), headers: _headers());
    return _decode(res);
  }

  Future<Map<String, dynamic>> deleteJson(String path) async {
    final res = await http.delete(_uri(path), headers: _headers());
    return _decode(res);
  }

  Future<List<int>> postSpeak(String text) async {
    final res = await http.post(
      _uri('/api/tts/speak'),
      headers: _headers(),
      body: jsonEncode({'text': text}),
    );
    if (res.statusCode >= 400) {
      Map<String, dynamic> body;
      try {
        body = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {
        body = {'error': res.body};
      }
      throw ApiException(res.statusCode, body['error']?.toString() ?? 'TTS failed');
    }
    return res.bodyBytes;
  }

  Future<Map<String, dynamic>> uploadAudio({
    required String path,
    required String filePath,
    String? transcript,
  }) async {
    return uploadMultipart(
      path: path,
      filePath: filePath,
      fields: {
        if (transcript != null && transcript.isNotEmpty) 'transcript': transcript,
      },
    );
  }

  Future<Map<String, dynamic>> uploadMultipart({
    required String path,
    String? filePath,
    String fileField = 'audio',
    Map<String, String> fields = const {},
  }) async {
    final req = http.MultipartRequest('POST', _uri(path));
    if (_token != null) req.headers['Authorization'] = 'Bearer $_token';
    req.fields.addAll(fields);
    if (filePath != null) {
      req.files.add(await http.MultipartFile.fromPath(fileField, filePath));
    }
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _decode(res);
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(res.body);
      body = decoded is Map<String, dynamic> ? decoded : {'data': decoded};
    } catch (_) {
      body = {'error': res.body.isEmpty ? 'Empty response' : res.body};
    }
    if (res.statusCode >= 400) {
      throw ApiException(res.statusCode, body['error']?.toString() ?? 'Request failed');
    }
    return body;
  }
}

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}
