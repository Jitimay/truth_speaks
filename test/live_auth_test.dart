import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase/supabase.dart';
import 'package:truth_speaks/live_auth.dart';

// Nothing listens on port 1, so any network call fails immediately.
GoTrueClient offlineAuth() => GoTrueClient(url: 'http://127.0.0.1:1/auth/v1');

String savedSession({required Duration expiresIn}) {
  String part(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final exp = DateTime.now().add(expiresIn).millisecondsSinceEpoch ~/ 1000;
  final token =
      '${part({'alg': 'HS256'})}.${part({'exp': exp, 'sub': 'u1'})}.sig';
  return jsonEncode({
    'access_token': token,
    'refresh_token': 'refresh',
    'token_type': 'bearer',
    'user': {'id': 'u1', 'aud': 'authenticated', 'created_at': ''},
  });
}

/// An auth server stand-in that records each request and answers the three
/// endpoints password recovery uses.
GoTrueClient recordingAuth(List<String> calls, {int verifyStatus = 200}) {
  final user = {'id': 'u1', 'aud': 'authenticated', 'created_at': ''};
  return GoTrueClient(
    url: 'https://example.test/auth/v1',
    flowType: AuthFlowType.implicit,
    httpClient: MockClient((request) async {
      final body = request.body.isEmpty ? '' : ' ${request.body}';
      calls.add('${request.method} ${request.url.path}$body');
      return switch (request.url.path) {
        '/auth/v1/recover' => http.Response('{}', 200),
        '/auth/v1/verify' when verifyStatus != 200 => http.Response(
          jsonEncode({'code': 'otp_expired', 'msg': 'Token has expired'}),
          verifyStatus,
        ),
        '/auth/v1/verify' => http.Response(
          jsonEncode({
            'access_token': savedSessionToken(),
            'refresh_token': 'refresh',
            'expires_in': 3600,
            'token_type': 'bearer',
            'user': user,
          }),
          200,
        ),
        '/auth/v1/user' => http.Response(jsonEncode(user), 200),
        _ => http.Response('{}', 404),
      };
    }),
  );
}

String savedSessionToken() =>
    jsonDecode(
          savedSession(expiresIn: const Duration(hours: 1)),
        )['access_token']
        as String;

void main() {
  group('password recovery', () {
    test('sends a code, then verifies it and sets the new password', () async {
      final calls = <String>[];
      final recovery = PasswordRecovery(recordingAuth(calls));

      await recovery.sendCode(' ana@example.org ');
      await recovery.reset(
        email: 'ana@example.org',
        code: ' 123456 ',
        newPassword: 'nouveau-secret',
      );

      expect(calls, hasLength(3));
      expect(calls[0], startsWith('POST /auth/v1/recover'));
      expect(calls[0], contains('"email":"ana@example.org"'));
      expect(calls[1], startsWith('POST /auth/v1/verify'));
      expect(calls[1], contains('"type":"recovery"'));
      expect(calls[1], contains('"token":"123456"'));
      expect(calls[2], startsWith('PUT /auth/v1/user'));
      expect(calls[2], contains('"password":"nouveau-secret"'));
    });

    test('an expired code does not change the password', () async {
      final calls = <String>[];
      final recovery = PasswordRecovery(
        recordingAuth(calls, verifyStatus: 403),
      );
      await expectLater(
        recovery.reset(
          email: 'ana@example.org',
          code: '123456',
          newPassword: 'nouveau-secret',
        ),
        throwsA(isA<AuthException>()),
      );
      expect(calls.where((call) => call.startsWith('PUT')), isEmpty);
    });

    test(
      'a malformed code or short password never reaches the server',
      () async {
        final calls = <String>[];
        final recovery = PasswordRecovery(recordingAuth(calls));
        for (final (code, password) in [
          ('12345', 'nouveau-secret'),
          ('abcdef', 'nouveau-secret'),
          ('123456', 'court'),
        ]) {
          await expectLater(
            recovery.reset(
              email: 'ana@example.org',
              code: code,
              newPassword: password,
            ),
            throwsA(isA<AuthException>()),
          );
        }
        expect(calls, isEmpty);
      },
    );
  });

  test('nothing saved means signed out', () async {
    final persistence = SessionPersistence(offlineAuth(), MemorySessionStore());
    expect(await persistence.restore(), isFalse);
    await persistence.dispose();
  });

  test(
    'a saved session survives a restart and is cleared on sign-out',
    () async {
      final store = MemorySessionStore()
        ..value = savedSession(expiresIn: const Duration(hours: 1));
      final auth = offlineAuth();
      final persistence = SessionPersistence(auth, store);

      expect(await persistence.restore(), isTrue);
      expect(auth.currentUser?.id, 'u1');
      await persistence.flush();
      expect(jsonDecode(store.value!)['refresh_token'], 'refresh');

      await auth.signOut(scope: SignOutScope.local).catchError((_) {});
      await pumpEventQueue();
      await persistence.flush();
      expect(store.value, isNull);
      await persistence.dispose();
    },
  );

  test('an unreadable session is forgotten', () async {
    final store = MemorySessionStore()..value = '{"access_token":null}';
    final persistence = SessionPersistence(offlineAuth(), store);
    expect(await persistence.restore(), isFalse);
    await pumpEventQueue();
    expect(store.value, isNull);
    await persistence.dispose();
  });

  test('an expired session is kept when the network is down', () async {
    final saved = savedSession(expiresIn: const Duration(hours: -1));
    final store = MemorySessionStore()..value = saved;
    final persistence = SessionPersistence(offlineAuth(), store);
    await expectLater(
      persistence.restore(),
      throwsA(isA<AuthRetryableFetchException>()),
    );
    expect(store.value, saved);
    await persistence.dispose();
  });
}
