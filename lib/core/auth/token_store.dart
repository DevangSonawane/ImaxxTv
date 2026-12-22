import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../app/app_info.dart';

/// Keeps the token pair and this install's deviceId in the platform keystore.
/// Tokens are also cached in memory so each request doesn't hit the keystore.
class TokenStore {
  TokenStore({FlutterSecureStorage? storage}) : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;

  static const _kAccess = 'auth.accessToken';
  static const _kRefresh = 'auth.refreshToken';
  static const _kDevice = 'device.id';
  static const _kProfile = 'profile.lastId';
  static const _kUser = 'user.lastId';
  static const _kReferral = 'referral.pendingCode';

  String? _access, _refresh;
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    _access = await _s.read(key: _kAccess);
    _refresh = await _s.read(key: _kRefresh);
    _loaded = true;
  }

  Future<String?> accessToken() async {
    await _load();
    return _access;
  }

  Future<String?> refreshToken() async {
    await _load();
    return _refresh;
  }

  Future<bool> get hasSession async => (await refreshToken()) != null;

  /// Saves `accessToken` / `refreshToken` from a login or refresh response.
  Future<void> save(Map<String, dynamic> data) async {
    final a = data['accessToken'] as String?, r = data['refreshToken'] as String?;
    if (a != null) {
      _access = a;
      await _s.write(key: _kAccess, value: a);
    }
    if (r != null) {
      _refresh = r;
      await _s.write(key: _kRefresh, value: r);
    }
    _loaded = true;
  }

  Future<void> clear() async {
    _access = _refresh = null;
    _loaded = true;
    await _s.delete(key: _kAccess);
    await _s.delete(key: _kRefresh);
    await _s.delete(key: _kProfile);
    await _s.delete(key: _kUser);
  }

  Future<String?> lastProfileId() => _s.read(key: _kProfile);
  Future<void> setLastProfileId(String? id) =>
      id == null ? _s.delete(key: _kProfile) : _s.write(key: _kProfile, value: id);

  /// Whose files (downloads) belong to this sign-in, readable without a connection.
  Future<String?> lastUserId() => _s.read(key: _kUser);
  Future<void> setLastUserId(String id) => _s.write(key: _kUser, value: id);

  /// A friend's referral code from a `/r/<code>` link, kept until there is an account to add it to.
  Future<String?> pendingReferral() => _s.read(key: _kReferral);
  Future<void> setPendingReferral(String? code) =>
      code == null ? _s.delete(key: _kReferral) : _s.write(key: _kReferral, value: code);

  /// Generated once on first launch and kept forever (survives logout).
  Future<String> deviceId() async {
    final existing = await _s.read(key: _kDevice);
    if (existing != null) return existing;
    final id = _uuidV4();
    await _s.write(key: _kDevice, value: id);
    return id;
  }

  /// `android_tv`, `fire_tv` or `jio_stb` when running on a television; null on phones.
  static String? tvPlatform;

  /// What this app calls itself to the API (sign-in, `/app/config`, `/ads/config`).
  static String get platform => tvPlatform ?? (Platform.isIOS ? 'ios' : 'android');

  static const _tvNames = {'android_tv': 'Android TV', 'fire_tv': 'Fire TV', 'jio_stb': 'Jio set-top box'};

  /// The `device` object every login sends.
  Future<Map<String, dynamic>> device() async => {
    'deviceId': await deviceId(),
    'platform': platform,
    'deviceName': AppInfo.deviceName ?? _tvNames[tvPlatform] ?? (Platform.isIOS ? 'iPhone' : 'Android phone'),
    'appVersion': AppInfo.version,
  };

  static String _uuidV4() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}
