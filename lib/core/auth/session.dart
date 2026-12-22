import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'models.dart';
import 'token_store.dart';

/// Where the app is in the login → profile → home flow.
enum SessionStage { loading, signedOut, choosingProfile, watching }

/// App-wide auth state plus every User API call (auth, account, profiles, PIN, devices).
/// Screens call these methods and catch [ApiException]; the session updates [stage]
/// and the app gate swaps screens.
class Session extends ChangeNotifier {
  Session({TokenStore? tokens, ApiClient? api}) : tokens = tokens ?? TokenStore() {
    this.api = api ?? ApiClient(this.tokens);
    this.api.onSessionExpired = _expire;
    this.api.onAccountBlocked = () => _expire(blocked: true);
  }

  final TokenStore tokens;
  late final ApiClient api;

  SessionStage _stage = SessionStage.loading;
  SessionStage get stage => _stage;

  User? _user;
  User? get user => _user;

  ProfilesState _profiles = const ProfilesState();
  ProfilesState get profiles => _profiles;

  Profile? _active;
  Profile? get activeProfile => _active;

  /// Set when the session ended by itself (revoked elsewhere, expired), for the login screen.
  String? expiredReason;

  /// Runs while the tokens still work, just before a sign-out or account deletion
  /// (push uses it: `DELETE /me/push-token` needs a login).
  Future<void> Function()? beforeSignOut;

  void _set(SessionStage s) {
    _stage = s;
    notifyListeners();
  }

  // ---------------------------------------------------------------- startup

  /// Restores a saved session on launch: signed in → "Who's watching", else welcome.
  Future<void> restore() async {
    if (!await tokens.hasSession) return _set(SessionStage.signedOut);
    try {
      _user = User.fromJson(await api.get('/me') as Map<String, dynamic>);
      await tokens.setLastUserId(_user!.id);
      await loadProfiles();
      _set(SessionStage.choosingProfile);
    } on ApiException catch (e) {
      if (e.isTemporary && _user == null) {
        // Offline, or the API is paused: keep the login and go to profiles, which offers a retry.
        _set(SessionStage.choosingProfile);
      } else if (_stage != SessionStage.signedOut) {
        await tokens.clear();
        _set(SessionStage.signedOut);
      }
    }
  }

  void _expire({bool blocked = false}) {
    if (_stage == SessionStage.signedOut) return;
    expiredReason = blocked
        ? 'This account has been blocked. Contact support for help.'
        : 'You were signed out. Please sign in again.';
    _clearLocal();
  }

  Future<void> _clearLocal() async {
    await tokens.clear();
    _user = null;
    _active = null;
    _profiles = const ProfilesState();
    _set(SessionStage.signedOut);
  }

  /// Saves tokens + user from any login response and moves to profile selection.
  Future<bool> _signedIn(dynamic data) async {
    final m = data as Map<String, dynamic>;
    await tokens.save(m);
    _user = User.fromJson(m['user'] as Map<String, dynamic>);
    await tokens.setLastUserId(_user!.id);
    expiredReason = null;
    try {
      await loadProfiles();
    } on ApiException catch (_) {}
    _set(SessionStage.choosingProfile);
    return m['isNewUser'] == true;
  }

  // ---------------------------------------------------------------- auth

  /// Email OTP (signs up new emails automatically). Returns `resendAfter` seconds.
  Future<int> sendOtp(String email) async {
    final d = await api.post('/auth/otp/send', body: {'email': email}) as Map<String, dynamic>;
    return (d['resendAfter'] as num?)?.toInt() ?? 60;
  }

  Future<int> resendOtp(String email) async {
    final d = await api.post('/auth/otp/resend', body: {'email': email}) as Map<String, dynamic>;
    return (d['resendAfter'] as num?)?.toInt() ?? 60;
  }

  /// Returns `isNewUser`.
  Future<bool> verifyOtp(String email, String otp) async => _signedIn(
    await api.post('/auth/otp/verify', body: {'email': email, 'otp': otp, 'device': await tokens.device()}),
  );

  Future<bool> signInWithGoogle(String idToken) async =>
      _signedIn(await api.post('/auth/google', body: {'idToken': idToken, 'device': await tokens.device()}));

  /// Password login with an email or a phone number.
  Future<void> login({required String identifier, required String password}) async {
    final isEmail = identifier.contains('@');
    await _signedIn(
      await api.post(
        '/auth/login',
        body: {isEmail ? 'email' : 'phone': identifier.trim(), 'password': password, 'device': await tokens.device()},
      ),
    );
  }

  /// Returns true if a verification code was emailed.
  Future<bool> register({required String name, String? email, String? phone, required String password}) async {
    final data = await api.post(
      '/auth/register',
      body: {
        'name': name.trim(),
        if (email != null && email.isNotEmpty) 'email': email.trim(),
        if (phone != null && phone.isNotEmpty) 'phone': phone.trim(),
        'password': password,
        'device': await tokens.device(),
      },
    ) as Map<String, dynamic>;
    final sent = data['emailVerificationSent'] == true;
    await _signedIn(data);
    return sent;
  }

  /// Seconds until another code can be sent.
  static int _resendAfter(dynamic d) => (d is Map ? d['resendAfter'] as num? : null)?.toInt() ?? 60;

  /// Returns `resendAfter` seconds.
  Future<int> forgotPassword(String email) async =>
      _resendAfter(await api.post('/auth/password/forgot', body: {'email': email}));

  /// Returns the reset token.
  Future<String> verifyResetOtp(String email, String otp) async {
    final d = await api.post('/auth/password/verify-otp', body: {'email': email, 'otp': otp}) as Map<String, dynamic>;
    return d['resetToken'] as String;
  }

  Future<void> resetPassword(String resetToken, String newPassword) =>
      api.post('/auth/password/reset', body: {'resetToken': resetToken, 'newPassword': newPassword});

  /// Returns `resendAfter` seconds.
  Future<int> sendRecovery(String email) async => _resendAfter(await api.post('/auth/recover', body: {'email': email}));

  Future<void> verifyRecovery(String email, String otp) async => _signedIn(
    await api.post('/auth/recover/verify', body: {'email': email, 'otp': otp, 'device': await tokens.device()}),
  );

  Future<void> logout() async {
    await _beforeSignOut();
    try {
      await api.post('/auth/logout', auth: true);
    } on ApiException catch (_) {}
    expiredReason = null;
    await _clearLocal();
  }

  Future<void> _beforeSignOut() async {
    try {
      await beforeSignOut?.call().timeout(const Duration(seconds: 5));
    } catch (_) {
      // Signing out never waits for this.
    }
  }

  /// Approves a TV sign-in code from this (logged in) phone.
  Future<Map<String, dynamic>> approveTvCode(String code) async =>
      await api.post('/auth/tv/approve', body: {'code': code.trim()}, auth: true) as Map<String, dynamic>;

  // ---------------------------------------------------------------- TV sign-in (device code)

  /// Starts "sign in with your phone" on a television.
  Future<DeviceCode> startDeviceCode() async => DeviceCode.fromJson(
    await api.post('/auth/device/code', body: {'device': await tokens.device()}) as Map<String, dynamic>,
  );

  /// One poll. `approved` hands out the login tokens once, so they are saved here and
  /// the session moves to "Who's watching".
  Future<DeviceCodeStatus> pollDeviceCode(String deviceCode) async {
    final d = await api.post('/auth/device/token', body: {'deviceCode': deviceCode}) as Map<String, dynamic>;
    switch (d['status']) {
      case 'approved':
        // The tokens sit next to `status`, or in a nested object.
        final login = {
          ...d,
          if (d['accessToken'] == null)
            ...?d.values.whereType<Map<String, dynamic>>().where((m) => m['accessToken'] != null).firstOrNull,
        };
        if (login['accessToken'] == null) throw ApiException('INTERNAL_ERROR', 'Sign-in failed. Please try again.');
        if (login['user'] == null) {
          await tokens.save(login);
          login['user'] = await api.get('/me');
        }
        await _signedIn(login);
        return DeviceCodeStatus.approved;
      case 'expired':
        return DeviceCodeStatus.expired;
      default:
        return DeviceCodeStatus.pending;
    }
  }

  // ---------------------------------------------------------------- account

  Future<User> refreshUser() async {
    _user = User.fromJson(await api.get('/me') as Map<String, dynamic>);
    notifyListeners();
    return _user!;
  }

  Future<User> updateMe(Map<String, dynamic> fields) async {
    _user = User.fromJson(await api.patch('/me', body: fields) as Map<String, dynamic>);
    notifyListeners();
    return _user!;
  }

  Future<void> changePassword({String? currentPassword, required String newPassword}) async {
    await api.put('/me/password', body: {'currentPassword': ?currentPassword, 'newPassword': newPassword});
    await refreshUser();
  }

  Future<int> sendEmailVerification() async {
    final d = await api.post('/me/email/verify/send', auth: true) as Map<String, dynamic>;
    return (d['resendAfter'] as num?)?.toInt() ?? 60;
  }

  Future<void> verifyEmail(String otp) async {
    _user = User.fromJson(await api.post('/me/email/verify', body: {'otp': otp}, auth: true) as Map<String, dynamic>);
    notifyListeners();
  }

  /// DELETE /me: logs out everywhere; recoverable for 30 days.
  Future<void> deleteAccount() async {
    await _beforeSignOut();
    await api.delete('/me');
    expiredReason = null;
    await _clearLocal();
  }

  Future<List<Device>> devices() async => [
    for (final d in await api.get('/me/devices') as List) Device.fromJson(d as Map<String, dynamic>),
  ];

  Future<void> removeDevice(String id) async {
    final d = await api.delete('/me/devices/$id') as Map<String, dynamic>;
    if (d['wasCurrentDevice'] == true) await _clearLocal();
  }

  // ---------------------------------------------------------------- parental PIN

  /// First PIN: only [newPin]. Changing it needs one of [currentPin], [password] or [otp].
  Future<void> setPin(String newPin, {String? currentPin, String? password, String? otp}) async {
    await api.put('/me/pin', body: {'newPin': newPin, 'currentPin': ?currentPin, 'password': ?password, 'otp': ?otp});
    await _afterPinChange();
  }

  /// Emails a code to reset the PIN. Returns `resendAfter` seconds.
  Future<int> forgotPin() async => _resendAfter(await api.post('/me/pin/forgot', auth: true));

  Future<void> removePin({String? currentPin, String? password, String? otp}) async {
    await api.post('/me/pin/remove', auth: true, body: {'currentPin': ?currentPin, 'password': ?password, 'otp': ?otp});
    await _afterPinChange();
  }

  Future<void> _afterPinChange() async {
    await refreshUser();
    await loadProfiles();
  }

  // ---------------------------------------------------------------- profiles

  Future<ProfilesState> loadProfiles() async {
    _profiles = ProfilesState.fromJson(await api.get('/profiles') as Map<String, dynamic>);
    notifyListeners();
    return _profiles;
  }

  /// Opens a profile. Throws `PROFILE_LOCKED` if it needs the PIN first ([unlockProfile]).
  Future<void> selectProfile(String id) async {
    final p = Profile.fromJson(await api.get('/profiles/$id') as Map<String, dynamic>);
    _active = p;
    await tokens.setLastProfileId(p.id);
    _set(SessionStage.watching);
  }

  /// Unlocks a locked profile on this device for 12 hours.
  Future<void> unlockProfile(String id, String pin) =>
      api.post('/profiles/$id/verify-pin', body: {'pin': pin}, auth: true);

  /// Back to "Who's watching".
  void switchProfile() {
    loadProfiles().catchError((_) => _profiles);
    _set(SessionStage.choosingProfile);
  }

  Future<Profile> createProfile(Map<String, dynamic> fields, {String? pin}) async {
    final p = Profile.fromJson(
      await api.post('/profiles', body: {...fields, 'pin': ?pin}, auth: true) as Map<String, dynamic>,
    );
    await loadProfiles();
    return p;
  }

  Future<Profile> updateProfile(String id, Map<String, dynamic> fields, {String? pin}) async {
    final p = Profile.fromJson(
      await api.patch('/profiles/$id', body: {...fields, 'pin': ?pin}) as Map<String, dynamic>,
    );
    if (_active?.id == id) _active = p;
    await loadProfiles();
    return p;
  }

  Future<void> deleteProfile(String id, {String? pin}) async {
    await api.delete('/profiles/$id', headers: {'X-Parental-Pin': ?pin});
    if (_active?.id == id) _active = null;
    await loadProfiles();
  }
}

/// The one session for the app.
Session session = Session();
