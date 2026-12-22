import 'package:google_sign_in/google_sign_in.dart';

/// The web (server) OAuth client ID the API checks Google tokens against:
/// `--dart-define=GOOGLE_SERVER_CLIENT_ID=….apps.googleusercontent.com`.
const _serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// iOS also needs its own client ID; Android finds it by package name and signing key.
const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

/// Gets a Google ID token for `POST /auth/google`. The button only shows when a client ID
/// was built in.
class GoogleAuth {
  GoogleAuth._();

  static bool get available => _serverClientId.isNotEmpty;
  static Future<void>? _ready;

  /// The ID token, or null when the viewer closed the account picker.
  static Future<String?> idToken() async {
    final google = GoogleSignIn.instance;
    await (_ready ??= google.initialize(
      serverClientId: _serverClientId,
      clientId: _iosClientId.isEmpty ? null : _iosClientId,
    ));
    try {
      return (await google.authenticate()).authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  /// So the next sign-in asks which account to use.
  static Future<void> forget() async {
    if (_ready == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }
}
