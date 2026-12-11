import 'dart:async';

import 'package:drugtime_mobile/core/auth/session_refresher.dart';
import 'package:drugtime_mobile/features/auth/data/sources/auth_api_exception.dart';
import 'package:drugtime_mobile/features/auth/data/sources/auth_session_store.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:flutter_test/flutter_test.dart';

AuthSession _stored({
  String access = 'a-1',
  Duration accessLeft = const Duration(minutes: -1),
  Duration refreshLeft = const Duration(days: 10),
}) =>
    AuthSession(
      userId: 'u-1',
      accessToken: access,
      expiresAt: DateTime.now().add(accessLeft),
      refreshToken: 'r-1',
      refreshExpiresAt: DateTime.now().add(refreshLeft),
      sessionKey: 'key-1',
      profileComplete: true,
    );

Map<String, dynamic> _response(String access, String refresh) => {
      'user_id': 'u-1',
      'session': {
        'access_token': access,
        'token_type': 'bearer',
        'session_type': 'mobile',
        'expires_at':
            DateTime.now().add(const Duration(minutes: 15)).toIso8601String(),
        'expires_in': 900,
        'refresh_token': refresh,
        'refresh_expires_at':
            DateTime.now().add(const Duration(days: 14)).toIso8601String(),
      },
      'profile_complete': true,
    };

void main() {
  late MemoryAuthSessionStore store;
  late List<String> calls;

  setUp(() {
    store = MemoryAuthSessionStore(_stored());
    calls = [];
  });

  SessionRefresher refresher(
          Future<Map<String, dynamic>> Function(String) refresh) =>
      SessionRefresher(
        store: store,
        refresh: (token) {
          calls.add(token);
          return refresh(token);
        },
      );

  test('200 → lưu phiên mới, giữ sessionKey', () async {
    final fresh = await refresher((_) async => _response('a-2', 'r-2'))
        .refresh('a-1');

    expect(fresh?.accessToken, 'a-2');
    expect(fresh?.sessionKey, 'key-1');
    expect(store.session?.refreshToken, 'r-2');
    expect(calls, ['r-1']);
  });

  test('hai lời gọi đồng thời chỉ gửi một request', () async {
    final gate = Completer<Map<String, dynamic>>();
    final r = refresher((_) => gate.future);

    final first = r.refresh('a-1');
    final second = r.refresh('a-1');
    gate.complete(_response('a-2', 'r-2'));

    expect((await first)?.accessToken, 'a-2');
    expect((await second)?.accessToken, 'a-2');
    expect(calls, hasLength(1));
  });

  test('store đã có token mới (isolate khác refresh) → không gọi server',
      () async {
    store.session = _stored(access: 'a-2', accessLeft: const Duration(minutes: 10));

    final fresh = await refresher((_) async => throw StateError('no call'))
        .refresh('a-1');

    expect(fresh?.accessToken, 'a-2');
    expect(calls, isEmpty);
  });

  test('401 → null, store giữ nguyên để app chính xử lý', () async {
    final fresh = await refresher((_) async =>
            throw const AuthApiException(AuthErrorKind.invalidCredentials))
        .refresh('a-1');

    expect(fresh, isNull);
    expect(store.session?.refreshToken, 'r-1');
  });

  test('lỗi mạng → ném lỗi, phiên giữ nguyên', () async {
    await expectLater(
      refresher((_) async =>
              throw const AuthApiException(AuthErrorKind.network))
          .refresh('a-1'),
      throwsA(isA<AuthApiException>()),
    );
    expect(store.session?.refreshToken, 'r-1');
  });

  test('refresh đã hết hạn hoặc chưa đăng nhập → null, không gọi server',
      () async {
    store.session = _stored(refreshLeft: const Duration(seconds: -1));
    expect(await refresher((_) async => _response('x', 'y')).refresh('a-1'),
        isNull);
    store.session = null;
    expect(await refresher((_) async => _response('x', 'y')).refresh('a-1'),
        isNull);
    expect(calls, isEmpty);
  });

  test('đăng xuất trong lúc chờ → không ghi lại phiên', () async {
    final gate = Completer<Map<String, dynamic>>();
    final pending = refresher((_) => gate.future).refresh('a-1');
    await Future<void>.delayed(Duration.zero);
    store.session = null;
    gate.complete(_response('a-2', 'r-2'));

    expect(await pending, isNull);
    expect(store.session, isNull);
  });
}
