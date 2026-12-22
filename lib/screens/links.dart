import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api/api_client.dart';
import '../core/auth/session.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../core/links/app_link.dart';
import '../core/payments/billing.dart';
import '../data/mock_data.dart';
import '../widgets/common.dart';
import 'account/account_screen.dart';
import 'auth/auth_widgets.dart';
import 'details_screen.dart';
import 'help/tickets_screen.dart';
import 'payments/billing_screen.dart';
import 'payments/plans_screen.dart';
import 'payments/subscription_screen.dart';
import 'payments/tv_payment_screen.dart';
import 'rewards_screen.dart';

/// Opens a web page in the in-app browser.
Future<void> openWeb(BuildContext context, Uri uri) => _launch(context, uri, LaunchMode.inAppBrowserView);

/// Opens another app: the store, e-mail, phone, WhatsApp.
Future<void> openOutside(BuildContext context, Uri uri) => _launch(context, uri, LaunchMode.externalApplication);

Future<void> _launch(BuildContext context, Uri uri, LaunchMode mode) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: mode);
  } catch (_) {}
  if (!ok && context.mounted) showToast(context, 'Nothing on this phone can open that.');
}

/// Share buttons: the title's name, and its web address once the website's domain is set.
void shareTitle(BuildContext context, Media m) {
  final box = context.findRenderObject() as RenderBox?;
  SharePlus.instance.share(
    ShareParams(
      text: AppLink.shareTitle(m.title, m.slug ?? m.titleId),
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}

/// Goes where a notification, push message or web link leads.
Future<void> openAppLink(BuildContext context, AppLink link) async {
  final nav = Navigator.of(context);
  void push(Widget page) => nav.push(SmoothRoute<void>(page));
  switch (link) {
    case TitleLink(:final idOrSlug):
      try {
        final m = await catalogue.resolve(idOrSlug);
        push(DetailsScreen(media: m));
      } on ApiException catch (e) {
        if (context.mounted) {
          showToast(context, e.code == 'TITLE_NOT_FOUND' ? 'This title isn\'t available.' : friendlyError(e));
        }
      }
    case WebLink(:final uri):
      await openWeb(context, uri);
    case ScreenLink(:final screen):
      push(switch (screen) {
        AppScreen.plans => const PlansScreen(),
        AppScreen.billing => const BillingScreen(),
        AppScreen.subscription => const SubscriptionScreen(),
        AppScreen.tickets => const TicketsScreen(),
      });
    case TicketLink(:final id):
      push(TicketScreen(id: id));
    case ReferralLink(:final code):
      if (session.user != null) push(RewardsScreen(friendCode: code));
    case ActivateLink(:final code):
      push(TvSignInScreen(code: code));
    case PayLink(:final code):
      if (billing.canPay) {
        push(TvPaymentScreen(code: code));
      } else if (websiteHost.isNotEmpty) {
        // Store builds don't take payments: the website does.
        await openWeb(context, Uri.https(websiteHost, '/pay', {'code': ?code}));
      } else {
        showToast(context, 'Open the web page shown on your TV to pay.');
      }
  }
}
