import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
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

void main() {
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
