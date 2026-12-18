import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Force the big-screen UI anywhere (emulator, desktop, phone) for testing:
///   flutter run --dart-define=BIG_SCREEN=true
const _forceBigScreen = bool.fromEnvironment('BIG_SCREEN');

/// Detects whether the app runs on a television (Android TV, Google TV, Fire TV).
class TvPlatform {
  TvPlatform._();
  static const _channel = MethodChannel('imaxx/platform');

  /// The API's platform name for this television: `android_tv`, `fire_tv` or `jio_stb`.
  static Future<String> name() async {
    try {
      return await _channel.invokeMethod<String>('tvPlatform') ?? 'android_tv';
    } on PlatformException {
      return 'android_tv';
    } on MissingPluginException {
      return 'android_tv';
    }
  }

  static Future<bool> isBigScreen() async {
    if (_forceBigScreen) return true;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _channel.invokeMethod<bool>('isTelevision') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
