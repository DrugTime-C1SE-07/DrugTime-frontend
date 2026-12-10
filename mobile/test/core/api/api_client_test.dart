import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/core/api/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late HttpServer server;
  late List<String?> authHeaders;
  late List<String> methods;
  late List<Uri> uris;
  late List<String> bodies;
  late List<String?> contentTypes;
  late int status;
  late String? retryAfterHeader;
  late String? errorBody;
  Completer<void>? responseGate;

  setUp(() async {
    authHeaders = [];
    methods = [];
    uris = [];
    bodies = [];
    contentTypes = [];
    status = 200;
    retryAfterHeader = null;
    errorBody = null;
    responseGate = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      authHeaders.add(request.headers.value(HttpHeaders.authorizationHeader));
      methods.add(request.method);
      uris.add(request.uri);
      contentTypes.add(request.headers.value(HttpHeaders.contentTypeHeader));
      bodies.add(await utf8.decodeStream(request));
      await responseGate?.future;
      request.response.statusCode = status;
      if (retryAfterHeader case final value?) {
        request.response.headers.set(HttpHeaders.retryAfterHeader, value);
      }
      if (status != 204) {
        request.response
          ..headers.contentType = ContentType.json
          ..write(status == 200
              ? '{"ok": true}'
              : (errorBody ?? '{"detail": "Invalid bearer token"}'));
      }
      await request.response.close();
    });
  });

  tearDown(() => server.close(force: true));

  Uri base() => Uri.parse('http://127.0.0.1:${server.port}');

  test('POST pinned token cannot borrow new account or sign it out on401',
      () async {
    status = 401;
    var unauthorized = 0;
    final client = ApiClient(
        baseUrl: base(),
        authTokenProvider: () async => 'B',
        onUnauthorized: () async {
          unauthorized++;
        });
    await expectLater(
        client.postJson('/catalog/medications/match',
            body: {'text': 'A'}, sessionToken: 'A', expectedStatus: 200),
        throwsA(isA<ApiException>()));
    expect(authHeaders.single, 'Bearer A');
    expect(unauthorized, 0);
  });

  test('POST expected200 rejects201 without changing defaults', () async {
    status = 201;
    final client = ApiClient(baseUrl: base());
    await expectLater(
        client.postJson('/catalog/medications/match',
            body: {'text': 'A'}, expectedStatus: 200),
        throwsA(isA<ApiException>()));
    expect(await client.postJson('/legacy', body: {}), isA<Map>());
  });

  test('late 401 from A cannot clear active account B', () async {
    status = 401;
    responseGate = Completer<void>();
    var token = 'A';
    var unauthorized = 0;
    final client = ApiClient(
        baseUrl: base(),
        authTokenProvider: () async => token,
        onUnauthorized: () async {
          unauthorized++;
        });
    final pending = client.getJson('/notifications');
    final assertion = expectLater(pending, throwsA(isA<ApiException>()));
    while (authHeaders.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    token = 'B';
    responseGate!.complete();
    await assertion;
    expect(authHeaders.single, 'Bearer A');
    expect(unauthorized, 0);
  });

  test('DELETE JSON keeps body and bearer, accepts only confirmed 204',
      () async {
    status = 204;
    final client = ApiClient(
        baseUrl: base(), authTokenProvider: () async => 'captured-session');
    expect(
        await client.deleteJson('/me/device-tokens',
            body: {'fcm_token': 'test'}, expectedStatus: 204),
        isNull);
    expect(methods, ['DELETE']);
    expect(jsonDecode(bodies.single), {'fcm_token': 'test'});
    expect(authHeaders.single, 'Bearer captured-session');
    status = 200;
    await expectLater(
        client.deleteJson('/me/device-tokens',
            body: {'fcm_token': 'test'}, expectedStatus: 204),
        throwsA(isA<ApiException>()));
  });

  test('getBytes trả body nhị phân và gắn bearer (task 5.11)', () async {
    final client =
        ApiClient(baseUrl: base(), authTokenProvider: () async => 'app-token');

    final bytes = await client.getBytes('/meal-images/42');

    expect(bytes, utf8.encode('{"ok": true}'));
    expect(methods.single, 'GET');
    expect(uris.single.path, '/meal-images/42');
    expect(authHeaders.single, 'Bearer app-token');
  });

  test('getBytes lỗi 404 ném ApiException giữ mã (task 5.11)', () async {
    status = 404;
    final client = ApiClient(baseUrl: base());

    await expectLater(
      client.getBytes('/meal-images/9'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
    );
  });

  test('gắn Authorization: Bearer khi có token', () async {
    final client =
        ApiClient(baseUrl: base(), authTokenProvider: () async => 'app-token');

    await client.postJson('/doses/batch', body: {});

    expect(authHeaders.single, 'Bearer app-token');
  });

  test('không gắn header khi chưa đăng nhập (token null)', () async {
    final client =
        ApiClient(baseUrl: base(), authTokenProvider: () async => null);

    await client.postJson('/doses/batch', body: {});

    expect(authHeaders.single, isNull);
  });

  test('401 gọi onUnauthorized rồi ném ApiException 401', () async {
    status = 401;
    var called = 0;
    final client = ApiClient(
      baseUrl: base(),
      authTokenProvider: () async => 'expired',
      onUnauthorized: () async => called++,
    );

    await expectLater(
      client.postJson('/doses/batch', body: {}),
      throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
    );
    expect(called, 1);
  });

  test('lỗi khác 401 không gọi onUnauthorized', () async {
    status = 403;
    var called = 0;
    final client =
        ApiClient(baseUrl: base(), onUnauthorized: () async => called++);

    await expectLater(
        client.postJson('/x', body: {}), throwsA(isA<ApiException>()));
    expect(called, 0);
  });

  test('getJson gửi GET kèm query đã mã hoá và giải mã JSON', () async {
    final client =
        ApiClient(baseUrl: base(), authTokenProvider: () async => 't');

    final result = await client.getJson('/catalog/medications',
        query: {'q': 'thuốc ho', 'limit': '5'});

    expect(result, {'ok': true});
    expect(methods.single, 'GET');
    expect(uris.single.path, '/catalog/medications');
    expect(uris.single.queryParameters, {'q': 'thuốc ho', 'limit': '5'});
    expect(bodies.single, isEmpty);
    expect(authHeaders.single, 'Bearer t');
  });

  test('patchJson gửi PATCH với body JSON', () async {
    final client = ApiClient(baseUrl: base());

    await client.patchJson('/medications/7', body: {'stopped': false});

    expect(methods.single, 'PATCH');
    expect(uris.single.path, '/medications/7');
    expect(jsonDecode(bodies.single), {'stopped': false});
  });

  test('delete nhận 204 trả null', () async {
    status = 204;
    final client = ApiClient(baseUrl: base());

    expect(await client.delete('/medications/7'), isNull);
    expect(methods.single, 'DELETE');
  });

  test('putJson gửi PUT đúng body và Bearer, chấp nhận 204', () async {
    status = 204;
    final client =
        ApiClient(baseUrl: base(), authTokenProvider: () async => 't');
    expect(
        await client.putJson('/profile', body: {'full_name': 'Mai'}), isNull);
    expect(methods.single, 'PUT');
    expect(uris.single.path, '/profile');
    expect(jsonDecode(bodies.single), {'full_name': 'Mai'});
    expect(authHeaders.single, 'Bearer t');
  });

  test('post gửi POST không body, không Content-Type, kèm Bearer', () async {
    final client =
        ApiClient(baseUrl: base(), authTokenProvider: () async => 't');

    final result = await client.post('/family/links/7/reject');

    expect(result, {'ok': true});
    expect(methods.single, 'POST');
    expect(uris.single.path, '/family/links/7/reject');
    expect(bodies.single, isEmpty);
    expect(contentTypes.single, isNull);
    expect(authHeaders.single, 'Bearer t');
  });

  test('postJson với body null vẫn gửi "null" (lý do cần post)', () async {
    final client = ApiClient(baseUrl: base());

    await client.postJson('/x', body: null);

    expect(bodies.single, 'null');
    expect(contentTypes.single, startsWith('application/json'));
  });

  test('post: lỗi 409 ném ApiException kèm mã và body', () async {
    status = 409;
    final client = ApiClient(baseUrl: base());

    await expectLater(
      client.post('/family/links/7/revoke'),
      throwsA(isA<ApiException>()
          .having((e) => e.statusCode, 'statusCode', 409)
          .having((e) => e.isTransient, 'isTransient', isFalse)),
    );
  });

  for (final call in <String, Future<Object?> Function(ApiClient)>{
    'GET': (c) => c.getJson('/medications'),
    'POST': (c) => c.post('/family/links/1/reject'),
    'PUT': (c) => c.putJson('/profile', body: {}),
    'PATCH': (c) => c.patchJson('/medications/1', body: {}),
    'DELETE': (c) => c.delete('/medications/1'),
  }.entries) {
    test('${call.key} nhận 401 gọi onUnauthorized', () async {
      status = 401;
      var called = 0;
      final client =
          ApiClient(baseUrl: base(), onUnauthorized: () async => called++);

      await expectLater(
        call.value(client),
        throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
      expect(called, 1);
    });
  }

  test('429 kèm Retry-After số giây → retryAfter', () async {
    status = 429;
    retryAfterHeader = '900';
    final client = ApiClient(baseUrl: base());

    await expectLater(
      client.postJson('/family/link-requests', body: {}),
      throwsA(isA<ApiException>()
          .having((e) => e.statusCode, 'statusCode', 429)
          .having(
              (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 900))),
    );
  });

  test('429 không có Retry-After → retryAfter null', () async {
    status = 429;
    final client = ApiClient(baseUrl: base());

    await expectLater(
      client.postJson('/family/link-requests', body: {}),
      throwsA(isA<ApiException>()
          .having((e) => e.retryAfter, 'retryAfter', isNull)),
    );
  });

  test('Retry-After dạng ngày giờ hoặc không dương → retryAfter null',
      () async {
    status = 429;
    final client = ApiClient(baseUrl: base());

    for (final value in ['Wed, 21 Oct 2026 07:28:00 GMT', '0', '-5']) {
      retryAfterHeader = value;
      await expectLater(
        client.postJson('/family/link-requests', body: {}),
        throwsA(isA<ApiException>()
            .having((e) => e.retryAfter, 'retryAfter', isNull)),
      );
    }
  });

  test('không kết nối được máy chủ ném ApiException tạm thời', () async {
    final port = server.port;
    await server.close(force: true);
    final client = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:$port'));

    await expectLater(
      client.getJson('/medications'),
      throwsA(isA<ApiException>()
          .having((e) => e.isTransient, 'isTransient', true)),
    );
  });

  test('gọi onAccountPendingDeletion khi 403 account_pending_deletion',
      () async {
    status = 403;
    errorBody = '{"detail": "account_pending_deletion"}';
    var triggered = 0;
    final client = ApiClient(
      baseUrl: base(),
      authTokenProvider: () async => 'session-a',
      onAccountPendingDeletion: () => triggered++,
    );

    await expectLater(
      client.getJson('/medications'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    expect(triggered, 1);
  });

  test('không gọi onAccountPendingDeletion cho 403 khác hoặc phiên cũ',
      () async {
    status = 403;
    errorBody = '{"detail": "khong_co_quyen"}';
    var triggered = 0;
    var activeToken = 'session-a';
    final client = ApiClient(
      baseUrl: base(),
      authTokenProvider: () async => activeToken,
      onAccountPendingDeletion: () => triggered++,
    );

    await expectLater(
      client.getJson('/medications'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    expect(triggered, 0);

    errorBody = '{"detail": "consent_revoked"}';
    await expectLater(
      client.getJson('/medications'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    expect(triggered, 0);

    // Response 403 account_pending_deletion trễ từ phiên A không được khóa phiên B.
    errorBody = '{"detail": "account_pending_deletion"}';
    responseGate = Completer<void>();
    final pending = client.getJson('/medications');
    final assertion = expectLater(pending, throwsA(isA<ApiException>()));
    while (authHeaders.length < 3) {
      await Future<void>.delayed(Duration.zero);
    }
    activeToken = 'session-b';
    responseGate!.complete();
    await assertion;
    expect(triggered, 0);
  });

  group('refresh access token (adhoc-20261209-jwt-session-revocation)', () {
    late List<String?> bearers;
    late String token;
    late int unauthorized;
    late List<String> refreshed;

    ApiClient client({
      required Future<String?> Function(String failed) refresh,
      Set<String> valid = const {'fresh'},
      int okStatus = 200,
    }) =>
        ApiClient(
          baseUrl: Uri.parse('https://api.test/'),
          authTokenProvider: () async => token,
          onUnauthorized: () async => unauthorized++,
          sessionRefresher: (failed) async {
            refreshed.add(failed);
            final next = await refresh(failed);
            if (next != null) token = next;
            return next;
          },
          httpClient: MockClient((r) async {
            final bearer = r.headers['Authorization'];
            bearers.add(bearer);
            return valid.contains(bearer?.replaceFirst('Bearer ', ''))
                ? http.Response('{"ok":true}', okStatus)
                : http.Response('{"detail":"x"}', 401);
          }),
        );

    setUp(() {
      bearers = [];
      token = 'stale';
      unauthorized = 0;
      refreshed = [];
    });

    test('401 → refresh một lần → gửi lại một lần với token mới', () async {
      final c = client(refresh: (_) async => 'fresh');
      expect(await c.postJson('/x', body: {'a': 1}), {'ok': true});
      expect(bearers, ['Bearer stale', 'Bearer fresh']);
      expect(refreshed, ['stale']);
      expect(unauthorized, 0);
    });

    test('refresh trả null (phiên chết) → onUnauthorized, không gửi lại',
        () async {
      final c = client(refresh: (_) async => null);
      await expectLater(c.getJson('/x'),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 's', 401)));
      expect(bearers, ['Bearer stale']);
      expect(unauthorized, 1);
    });

    test('request gửi lại vẫn 401 → onUnauthorized, không refresh lần hai',
        () async {
      final c = client(refresh: (_) async => 'fresh', valid: const {});
      await expectLater(c.getJson('/x'), throwsA(isA<ApiException>()));
      expect(bearers, ['Bearer stale', 'Bearer fresh']);
      expect(refreshed, hasLength(1));
      expect(unauthorized, 1);
    });

    test('lỗi mạng khi refresh → ApiException tạm thời, không đăng xuất',
        () async {
      final c = client(refresh: (_) async => throw Exception('offline'));
      await expectLater(
          c.getJson('/x'),
          throwsA(isA<ApiException>()
              .having((e) => e.isTransient, 'transient', isTrue)));
      expect(unauthorized, 0);
    });

    test('token truyền tay (sessionToken) không refresh', () async {
      final c = client(refresh: (_) async => 'fresh');
      await expectLater(
          c.postJson('/x', body: {}, sessionToken: 'pinned'),
          throwsA(isA<ApiException>()));
      expect(refreshed, isEmpty);
      expect(bearers, ['Bearer pinned']);
    });

    test('phiên đã đổi trong lúc refresh (null) → không đăng xuất phiên mới',
        () async {
      final c = client(refresh: (_) async {
        token = 'other-account';
        return null;
      });
      await expectLater(c.getJson('/x'), throwsA(isA<ApiException>()));
      expect(unauthorized, 0);
    });
  });
}
