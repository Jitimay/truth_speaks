import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase/supabase.dart';

/// OAuth client IDs from Google Cloud. They are public identifiers, not
/// secrets. The web client ID is the one configured in Supabase Auth.
const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
const googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

bool get googleSignInConfigured {
  if (kIsWeb || googleWebClientId.isEmpty) return false;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => true,
    TargetPlatform.iOS => googleIosClientId.isNotEmpty,
    _ => false,
  };
}

/// Where the signed-in session (including its refresh token) is kept.
abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String session);
  Future<void> clear();
}

/// Keeps the session in the iOS Keychain or Android encrypted storage, so a
/// participant stays signed in across restarts without exposing the refresh
/// token to backups or other apps.
class SecureSessionStore implements SessionStore {
  const SecureSessionStore();
  static const _key = 'truthspeaks.session.v1';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String session) =>
      _storage.write(key: _key, value: session);
  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class MemorySessionStore implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String session) async => value = session;
  @override
  Future<void> clear() async => value = null;
}

/// Mirrors the auth client's session into a [SessionStore] and restores it.
class SessionPersistence {
  SessionPersistence(this.auth, this.store) {
    _subscription = auth.onAuthStateChange.listen(
      (state) => unawaited(_save(state)),
      onError: (Object _) {},
    );
  }

  final GoTrueClient auth;
  final SessionStore store;
  late final StreamSubscription<AuthState> _subscription;
  Future<void> _writes = Future.value();

  Future<void> _save(AuthState state) {
    final session = state.session;
    final Future<void> Function() write = switch (state.event) {
      AuthChangeEvent.signedOut => store.clear,
      _ when session != null => () => store.write(jsonEncode(session.toJson())),
      _ => () async {},
    };
    return _writes = _writes.then((_) => write()).catchError((Object _) {});
  }

  /// Restores a saved session, refreshing it if it has expired. Returns
  /// whether a session is active. A session the server rejects is
  /// forgotten; a network failure keeps it for the next attempt.
  Future<bool> restore() async {
    final String? saved;
    try {
      saved = await store.read();
    } catch (_) {
      return false;
    }
    if (saved == null) return false;
    try {
      await auth.recoverSession(saved).timeout(const Duration(seconds: 15));
      return auth.currentSession != null;
    } on AuthRetryableFetchException {
      rethrow;
    } on AuthException {
      await store.clear();
      return false;
    }
  }

  /// Waits until every session change so far has been stored.
  Future<void> flush() => _writes;

  Future<void> dispose() => _subscription.cancel();
}

/// Resets a forgotten password with the 6-digit code from Supabase's
/// recovery email, so no deep link back into the app is needed.
///
/// The project's "Reset Password" email template must show `{{ .Token }}`.
class PasswordRecovery {
  const PasswordRecovery(this.auth);
  final GoTrueClient auth;

  static const timeout = Duration(seconds: 15);
  static final _code = RegExp(r'^\d{6}$');

  static bool validCode(String code) => _code.hasMatch(code.trim());
  static bool validPassword(String password) => password.length >= 8;

  /// Sends the recovery email. Supabase answers the same way whether or not
  /// the address has an account, so this reveals nothing about who is
  /// registered.
  Future<void> sendCode(String email) =>
      auth.resetPasswordForEmail(email.trim()).timeout(timeout);

  /// Signs in with the code, then sets the new password on that session.
  Future<void> reset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (!validCode(code)) {
      throw const AuthException('The recovery code has six digits.');
    }
    if (!validPassword(newPassword)) {
      throw const AuthException('The password is too short.');
    }
    await auth
        .verifyOTP(
          type: OtpType.recovery,
          email: email.trim(),
          token: code.trim(),
        )
        .timeout(timeout);
    await auth
        .updateUser(UserAttributes(password: newPassword))
        .timeout(timeout);
  }
}

/// Signs in to Supabase with a Google account chosen on the device.
///
/// The ID token carries the SHA-256 of a random nonce; Supabase verifies it
/// against the raw nonce, so an ID token issued to another app or captured
/// elsewhere cannot be replayed here.
class GoogleAuth {
  GoogleAuth._();
  static final instance = GoogleAuth._();

  Future<void>? _initialized;
  late final String _rawNonce = _randomNonce();

  static String _randomNonce() {
    final random = Random.secure();
    return base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
  }

  Future<void> _initialize() => _initialized ??= GoogleSignIn.instance
      .initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? googleIosClientId
            : null,
        serverClientId: googleWebClientId,
        nonce: sha256.convert(utf8.encode(_rawNonce)).toString(),
      )
      .catchError((Object error) {
        _initialized = null;
        throw error;
      });

  /// Returns null if the participant closed the Google account picker.
  Future<AuthResponse?> signIn(GoTrueClient auth) async {
    await _initialize();
    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      rethrow;
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthException('Google did not return an ID token.');
    }
    return auth
        .signInWithIdToken(
          provider: OAuthProvider.google,
          idToken: idToken,
          nonce: _rawNonce,
        )
        .timeout(const Duration(seconds: 15));
  }

  /// Forgets the device's Google account choice so the picker shows again.
  Future<void> signOut() async {
    if (_initialized == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Supabase sign-out has already happened; nothing else to undo.
    }
  }
}
