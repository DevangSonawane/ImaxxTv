import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// This build's version and this device's name, sent on every sign-in and used for the
/// update check. Loaded once in `main()`; the defaults are for tests.
class AppInfo {
  AppInfo._();

  static String version = '1.0.0';

  /// "Google Pixel 8"; null when the system doesn't say.
  static String? deviceName;

  static Future<void> load() async {
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        final maker = a.manufacturer.trim(), model = a.model.trim();
        final name = model.toLowerCase().startsWith(maker.toLowerCase()) ? model : '$maker $model'.trim();
        if (name.isNotEmpty) deviceName = '${name[0].toUpperCase()}${name.substring(1)}';
      } else if (Platform.isIOS) {
        final i = await info.iosInfo;
        deviceName = i.modelName;
      }
    } catch (_) {}
  }
}
