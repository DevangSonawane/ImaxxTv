import 'dart:convert';

/// The website, e.g. `www.example.com`: `--dart-define=WEBSITE_HOST=…`. It makes links to
/// it open the app (Android reads the same define in build.gradle.kts) and puts a title's
/// address in shared text. Empty until the domain is decided.
const websiteHost = String.fromEnvironment('WEBSITE_HOST');

/// Somewhere a notification, push message or web link leads to.
sealed class AppLink {
  const AppLink();

  /// `{type, value}`, or the same as a JSON string (push `data.deepLink`). Null when there
  /// is none or it isn't known to this version.
  static AppLink? parse(Object? raw) {
    var v = raw;
    if (v is String) {
      try {
        v = jsonDecode(v);
      } catch (_) {
        return null;
      }
    }
    if (v is! Map) return null;
    final value = '${v['value'] ?? ''}'.trim();
    if (value.isEmpty) return null;
    switch (v['type']) {
      case 'title':
        return TitleLink(value);
      case 'url':
        final u = Uri.tryParse(value);
        // Only web addresses: never an intent or a file from a message.
        if (u == null || !(u.isScheme('https') || u.isScheme('http')) || u.host.isEmpty) return null;
        return WebLink(u);
      case 'screen':
        return _screen(value);
    }
    return null;
  }

  static AppLink? _screen(String path) {
    final p = path.replaceAll(RegExp(r'^/+|/+$'), '');
    if (p == 'plans') return const ScreenLink(AppScreen.plans);
    if (p == 'account/billing') return const ScreenLink(AppScreen.billing);
    if (p == 'account/subscription') return const ScreenLink(AppScreen.subscription);
    final ticket = RegExp(r'^support/tickets/([^/]+)$').firstMatch(p);
    if (ticket != null) return TicketLink(ticket.group(1)!);
    if (p == 'support/tickets') return const ScreenLink(AppScreen.tickets);
    return null;
  }

  /// A link the app was opened with: `https://<website>/r/<code>`, `/activate?code=…`,
  /// `/pay?code=…`, `/title/<slug>`, or the same paths as `imaxxtv://…`.
  static AppLink? fromUri(Uri u) {
    final s = [if (u.isScheme('imaxxtv') && u.host.isNotEmpty) u.host, ...u.pathSegments.where((x) => x.isNotEmpty)];
    if (s.isEmpty) return null;
    if (s.first == 'activate') return ActivateLink(u.queryParameters['code']);
    if (s.first == 'pay') return PayLink(u.queryParameters['code']);
    if (s.length >= 2 && s.first == 'r' && RegExp(r'^[A-Za-z0-9_-]{1,12}$').hasMatch(s[1])) {
      return ReferralLink(s[1].toUpperCase());
    }
    if (s.length >= 2 && const {'title', 'titles', 'movie', 'movies', 'series', 'watch'}.contains(s.first)) {
      return TitleLink(s[1]);
    }
    return _screen(s.join('/'));
  }

  /// Text to share a title with; the address is added once [websiteHost] is set.
  static String shareTitle(String title, String slug, {String host = websiteHost}) =>
      'Watch $title on IMAXX TV${host.isEmpty ? '' : '\nhttps://$host/title/${Uri.encodeComponent(slug)}'}';
}

class TitleLink extends AppLink {
  const TitleLink(this.idOrSlug);
  final String idOrSlug;
}

class WebLink extends AppLink {
  const WebLink(this.uri);
  final Uri uri;
}

enum AppScreen { plans, billing, subscription, tickets }

class ScreenLink extends AppLink {
  const ScreenLink(this.screen);
  final AppScreen screen;
}

class TicketLink extends AppLink {
  const TicketLink(this.id);
  final String id;
}

/// A friend's invitation.
class ReferralLink extends AppLink {
  const ReferralLink(this.code);
  final String code;
}

/// "Pay on your phone" from the QR code on a television.
class PayLink extends AppLink {
  const PayLink(this.code);
  final String? code;
}

/// "Sign in on TV" from the QR code on a television.
class ActivateLink extends AppLink {
  const ActivateLink(this.code);
  final String? code;
}
