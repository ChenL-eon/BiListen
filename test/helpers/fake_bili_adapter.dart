import 'dart:convert';

import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/bili/models/bili_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// 记录一次已穿过拦截器链的最终请求（含签名后的 query 和最终 Cookie/Header）。
class RecordedRequest {
  const RecordedRequest({required this.uri, required this.headers});

  final Uri uri;
  final Map<String, dynamic> headers;

  String? get cookie => headers['Cookie']?.toString();
}

typedef FakeRouteHandler = Future<ResponseBody> Function(
  RequestOptions options,
);

/// 测试用假 HttpClientAdapter：完全离线，记录所有请求并按自定义函数返回响应。
class FakeHttpClientAdapter implements HttpClientAdapter {
  FakeHttpClientAdapter(this.handler);

  final FakeRouteHandler handler;
  final List<RecordedRequest> requests = [];

  int countWhere(bool Function(RecordedRequest r) test) =>
      requests.where(test).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(
      RecordedRequest(
        uri: options.uri,
        headers: Map<String, dynamic>.from(options.headers),
      ),
    );
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(
  Object json, {
  int statusCode = 200,
  List<String>? setCookies,
}) {
  return ResponseBody.fromString(
    jsonEncode(json),
    statusCode,
    headers: {
      if (setCookies != null && setCookies.isNotEmpty) 'set-cookie': setCookies,
    },
  );
}

ResponseBody rawResponse(
  String body, {
  int statusCode = 200,
  List<String>? setCookies,
}) {
  return ResponseBody.fromString(
    body,
    statusCode,
    headers: {
      if (setCookies != null && setCookies.isNotEmpty) 'set-cookie': setCookies,
    },
  );
}

/// 组装注入 FakeAdapter 的测试 BiliClient（默认带 InMemoryCookieStore）。
BiliClient buildFakeClient(
  FakeHttpClientAdapter adapter, {
  CookieStore? store,
  bool seedWbiKeys = true,
}) {
  final client = BiliClient(cookieStore: store ?? InMemoryCookieStore());
  client.dio.httpClientAdapter = adapter;
  if (seedWbiKeys) {
    client.wbiKeyStore.seed(
      const WbiKeys(
        '7cd084941338484aae1ad9425b84077c',
        '4932caff0ff746eab6f01bf08b70ac45',
      ),
    );
  }
  return client;
}
