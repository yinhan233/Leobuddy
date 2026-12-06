import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

List<Json> jsonRows(Object? value) =>
    (value as List? ?? const []).whereType<Json>().toList();

class ApiException implements Exception {
  const ApiException(this.message, {this.status, this.details});

  final String message;
  final int? status;
  final Json? details;

  @override
  String toString() => message;
}

class ApiEvent {
  const ApiEvent(this.name, this.data);

  final String name;
  final Json data;
}

final apiBaseUrlProvider = Provider<String>((ref) {
  const configured = String.fromEnvironment('LEOBUDDY_API_URL');
  return configured.isEmpty ? 'http://127.0.0.1:8000' : configured;
});

final httpClientProvider = Provider<http.Client Function()>(
  (ref) => http.Client.new,
);

final guestApiProvider = Provider<ApiClient>((ref) {
  final api =
      ApiClient(ref.watch(httpClientProvider)(), ref.watch(apiBaseUrlProvider));
  ref.onDispose(api.close);
  return api;
});

class ApiClient {
  ApiClient(this._client, String baseUrl, {this.token})
      : _base = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _base;
  final String? token;
  bool closed = false;

  // Flutter web streams accumulate and parse UTF-8 across arbitrary fetch chunks.
  static const _timeout = Duration(seconds: 75);

  void close() {
    closed = true;
    _client.close();
  }

  Uri _uri(String path, Map<String, String>? query) =>
      Uri.parse('$_base$path').replace(queryParameters: query);

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<Json> get(String path, {Map<String, String>? query}) =>
      request('GET', path, query: query);
  Future<Json> post(String path, [Json? data]) =>
      request('POST', path, data: data);

  Future<List<Json>> getList(String path) async {
    final req = http.Request('GET', _uri(path, null))..headers.addAll(_headers);
    return jsonRows(await _readJson(await _send(req)));
  }

  Future<Json> request(
    String method,
    String path, {
    Json? data,
    Map<String, String>? query,
  }) async {
    final req = http.Request(method, _uri(path, query))
      ..headers.addAll(_headers);
    if (data != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(data);
    }
    return await _readJson(await _send(req)) as Json;
  }

  Future<Json> upload(String path, http.MultipartFile file) async {
    final req = http.MultipartRequest('POST', _uri(path, null))
      ..headers.addAll(_headers)
      ..files.add(file);
    return await _readJson(await _send(req)) as Json;
  }

  Future<http.StreamedResponse> _send(http.BaseRequest req) async {
    try {
      return await _client.send(req).timeout(_timeout);
    } on http.ClientException {
      throw const ApiException('无法连接 LeoBuddy 服务，请检查网络后重试。');
    } on TimeoutException {
      throw const ApiException('请求超时，请稍后重试。');
    }
  }

  Future<Object> _readJson(http.StreamedResponse response) async {
    final body = await response.stream.bytesToString(utf8).timeout(_timeout);
    if (body.isEmpty && response.statusCode == 204) return {};
    Object? data;
    try {
      data = jsonDecode(body);
    } on FormatException {
      // A proxy may return an HTML error page.
    }
    if (response.statusCode >= 400) {
      final detail = data is Json ? data['detail'] : null;
      throw ApiException(
        switch (detail) {
          String message => message,
          Json details when details['message'] is String =>
            details['message'] as String,
          List _ => '请核对输入内容后重试。',
          _ => '请求失败（${response.statusCode}），请稍后重试。',
        },
        status: response.statusCode,
        details: detail is Json ? detail : null,
      );
    }
    return data ?? (throw const ApiException('服务返回的数据格式有误。'));
  }

  Stream<ApiEvent> chat(Json data) async* {
    final req = http.Request('POST', _uri('/api/chat/stream', null))
      ..headers.addAll(_headers)
      ..headers['Accept'] = 'text/event-stream'
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(data);
    final response = await _send(req);
    if (response.statusCode >= 400) {
      await _readJson(response);
    }
    final session = response.headers['x-session-id'];
    if (session != null) yield ApiEvent('session', {'id': session});

    String? event;
    final payload = <String>[];
    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .timeout(_timeout);
    await for (final line in lines) {
      if (line.startsWith('event:')) {
        event = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        payload.add(line.substring(5).trimLeft());
      } else if (line.isEmpty) {
        if (event != null && payload.isNotEmpty) {
          yield ApiEvent(event, jsonDecode(payload.join('\n')) as Json);
        }
        event = null;
        payload.clear();
      }
    }
  }
}

String apiErrorMessage(Object error) => switch (error) {
      ApiException() => error.message,
      TimeoutException() => '请求超时，请稍后重试。',
      _ => '操作失败，请稍后重试。',
    };
