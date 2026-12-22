import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

import '../auth/session.dart';
import 'app_link.dart';

/// Holds the link the app was opened with (web link, push message) until the app can show
/// it: after sign-in and "Who's watching" for most, right after sign-in for TV codes, and
/// without a sign-in for paying.
class IncomingLinks extends ChangeNotifier {
  AppLink? _pending;
  StreamSubscription<Uri>? _sub;

  /// Listens for links that open the app. Phones only.
  void listen() {
    _sub ??= AppLinks().uriLinkStream.listen((u) => add(AppLink.fromUri(u)), onError: (_) {});
  }

  void add(AppLink? link) {
    if (link == null) return;
    // A friend's code survives the sign-up, even if the app closes in between.
    if (link is ReferralLink && session.user == null) {
      unawaited(session.tokens.setPendingReferral(link.code));
      if (session.stage == SessionStage.signedOut) return;
    }
    _pending = link;
    notifyListeners();
  }

  /// The link to open now, once; null when there is none or it has to wait.
  AppLink? take() {
    final l = _pending;
    if (l == null) return null;
    final ready = switch (session.stage) {
      SessionStage.watching => true,
      SessionStage.choosingProfile => l is ActivateLink || l is ReferralLink || l is PayLink,
      SessionStage.signedOut => l is PayLink,
      _ => false,
    };
    if (!ready) return null;
    _pending = null;
    return l;
  }
}

IncomingLinks incomingLinks = IncomingLinks();
