import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../auth/session.dart';
import '../auth/token_store.dart';
import 'app_info.dart';

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
Map<String, dynamic> _map(Object? v) => v is Map<String, dynamic> ? v : const {};

/// One published content page: terms, privacy, refund policy, about…
class PageRef {
  const PageRef({required this.slug, required this.title});
  final String slug, title;

  factory PageRef.fromJson(Map<String, dynamic> j) =>
      PageRef(slug: '${j['slug']}', title: _str(j['title']) ?? '${j['slug']}');
}

/// `GET /pages/{slug}`: [body] is Markdown.
class ContentPage {
  const ContentPage({required this.title, required this.body, this.updatedAt});
  final String title, body;
  final DateTime? updatedAt;

  factory ContentPage.fromJson(Map<String, dynamic> j) =>
      ContentPage(title: _str(j['title']) ?? '', body: _str(j['body']) ?? '', updatedAt: _date(j['updatedAt']));
}

/// How to reach support, from `/app/config`. All null until the admin fills them in.
class SupportContact {
  const SupportContact({this.email, this.phone, this.whatsapp, this.hours});
  final String? email, phone, whatsapp, hours;

  bool get isEmpty => email == null && phone == null && whatsapp == null;

  /// wa.me wants digits only.
  Uri? get whatsappUri =>
      whatsapp == null ? null : Uri.parse('https://wa.me/${whatsapp!.replaceAll(RegExp(r'[^0-9]'), '')}');

  factory SupportContact.fromJson(Map<String, dynamic> j) => SupportContact(
    email: _str(j['email']),
    phone: _str(j['phone']),
    whatsapp: _str(j['whatsapp']),
    hours: _str(j['hours']),
  );
}

/// `GET /app/config`.
class AppConfig {
  const AppConfig({
    this.maintenanceMessage,
    this.maintenanceEndsAt,
    this.updateRequired = false,
    this.updateAvailable = false,
    this.latestVersion,
    this.storeUrl,
    this.support = const SupportContact(),
    this.legal = const {},
    this.pages = const [],
  });

  /// Null when the service is up.
  final String? maintenanceMessage;
  final DateTime? maintenanceEndsAt;
  final bool updateRequired, updateAvailable;
  final String? latestVersion, storeUrl;
  final SupportContact support;

  /// `termsUrl`, `privacyUrl`, `refundUrl`, `aboutUrl`: only the ones that are set.
  final Map<String, String> legal;
  final List<PageRef> pages;

  factory AppConfig.fromJson(Map<String, dynamic> j) {
    final m = _map(j['maintenance']), u = _map(j['update']);
    return AppConfig(
      maintenanceMessage: m['enabled'] == true ? (_str(m['message']) ?? AppStatus.defaultMaintenance) : null,
      maintenanceEndsAt: _date(m['endsAt']),
      updateRequired: u['required'] == true,
      updateAvailable: u['available'] == true,
      latestVersion: _str(u['latestVersion']),
      storeUrl: _str(u['storeUrl']),
      support: SupportContact.fromJson(_map(j['support'])),
      legal: {
        for (final e in _map(j['legal']).entries)
          if (_str(e.value) != null) e.key: _str(e.value)!,
      },
      pages: [
        for (final p in (j['pages'] is List ? j['pages'] as List : const []).whereType<Map<String, dynamic>>())
          PageRef.fromJson(p),
      ],
    );
  }
}

/// Is the service up, is this version allowed, and who to contact. Every screen sits
/// under it: maintenance and forced updates cover the whole app.
class AppStatus extends ChangeNotifier {
  AppStatus({ApiClient? api}) : _own = api;

  final ApiClient? _own;
  ApiClient get _api => _own ?? session.api;

  static const defaultMaintenance = 'IMAXX TV is being updated. Please try again in a little while.';

  AppConfig _config = const AppConfig();
  AppConfig get config => _config;

  String? _maintenance;
  bool _updateDismissed = false;

  /// Set: cover the app with "We'll be back soon".
  String? get maintenance => _maintenance;
  bool get mustUpdate => _config.updateRequired;

  /// Offer once per launch; the viewer may say "Later".
  bool get offerUpdate => !mustUpdate && _config.updateAvailable && !_updateDismissed;

  void dismissUpdate() {
    _updateDismissed = true;
    notifyListeners();
  }

  /// Follows `503 MAINTENANCE` from every call of [s].
  void attach(Session s) => s.api.onMaintenance = (message) {
    if (_maintenance == message) return;
    _maintenance = message;
    notifyListeners();
  };

  /// Reads the config. Failures keep what is known: the app must start without it.
  Future<void> load() async {
    try {
      final path = '/app/config?platform=${TokenStore.platform}&version=${Uri.encodeQueryComponent(AppInfo.version)}';
      _config = AppConfig.fromJson(_map(await _api.get(path, auth: false)));
      _maintenance = _config.maintenanceMessage;
      notifyListeners();
    } on ApiException catch (_) {}
  }

  /// "Try again" on the maintenance screen. When the service is back, a login that could
  /// not be checked at launch is checked now.
  Future<void> retry() async {
    await load();
    if (_maintenance == null && session.user == null && session.stage != SessionStage.signedOut) {
      await session.restore();
    }
  }

  /// `GET /pages`: links for Settings and sign-up.
  Future<List<PageRef>> pages() async => [
    for (final p in (await _api.get('/pages', auth: false) as List).whereType<Map<String, dynamic>>())
      PageRef.fromJson(p),
  ];

  /// `404 PAGE_NOT_FOUND` when it isn't published.
  Future<ContentPage> page(String slug) async =>
      ContentPage.fromJson(_map(await _api.get('/pages/${Uri.encodeComponent(slug)}', auth: false)));
}

/// The one app status.
AppStatus appStatus = AppStatus();
