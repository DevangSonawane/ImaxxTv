import 'package:flutter/material.dart';

import '../core/account/inbox.dart';
import '../core/auth/session.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../core/downloads/downloads.dart';
import '../core/payments/billing.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/rails.dart';
import 'account/account_screen.dart';
import 'downloads_screen.dart';
import 'help/help_screen.dart';
import 'me_list_screen.dart';
import 'notifications_screen.dart';
import 'payments/subscription_screen.dart';
import 'payments/tv_payment_screen.dart';
import 'profiles/profile_avatar.dart';
import 'rewards_screen.dart';
import 'settings/app_settings_screen.dart';

class MySpaceScreen extends StatefulWidget {
  const MySpaceScreen({super.key, this.gradient = AppColors.goldGradient});
  final Gradient gradient;

  @override
  State<MySpaceScreen> createState() => _MySpaceScreenState();
}

class _MySpaceScreenState extends State<MySpaceScreen> {
  List<Media> _myList = const [], _continue = const [], _history = const [], _recommended = const [];
  String _recommendedTitle = 'Recommended for you';

  @override
  void initState() {
    super.initState();
    catalogue.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    catalogue.removeListener(_load);
    super.dispose();
  }

  /// `/me/watchlist`, `/me/continue-watching`, `/me/history` for this profile.
  Future<void> _load() async {
    final results = await Future.wait([
      catalogue.watchlist().catchError((_) => _myList),
      catalogue.continueWatching().catchError((_) => _continue),
      catalogue.history().catchError((_) => _history),
    ]);
    final rec = await catalogue.recommendedRow().catchError((_) => (title: _recommendedTitle, items: _recommended));
    if (!mounted) return;
    setState(() {
      _myList = results[0];
      _continue = results[1];
      _history = results[2];
      _recommended = rec.items;
      _recommendedTitle = rec.title;
    });
  }

  @override
  Widget build(BuildContext context) {
    final gradient = widget.gradient;
    final top = MediaQuery.paddingOf(context).top;
    return ListView(
      padding: EdgeInsets.only(top: top + 12, bottom: 130),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.page),
          child: Row(
            children: [
              Text('My Space', style: AppText.h1),
              const Spacer(),
              ListenableBuilder(
                listenable: inbox,
                builder: (context, _) => IconButton(
                  tooltip: 'Notifications',
                  onPressed: () => _open(const NotificationsScreen()),
                  icon: Badge(
                    isLabelVisible: inbox.unread > 0,
                    label: Text(inbox.unread > 99 ? '99+' : '${inbox.unread}'),
                    backgroundColor: AppColors.gold,
                    textColor: AppColors.onGold,
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'App Settings',
                onPressed: () => _open(const AppSettingsScreen()),
                icon: const Icon(Icons.settings_outlined),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            final p = session.activeProfile;
            return Pressable(
              scale: 0.98,
              onTap: session.switchProfile,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(18)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: p == null
                          ? Container(
                              width: 84,
                              height: 84,
                              color: AppColors.surfaceHigh,
                              child: const Icon(Icons.person_rounded, size: 52, color: AppColors.textMuted),
                            )
                          : ProfileAvatar(avatar: p.avatar, kids: p.isKids, size: 84),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(p?.name ?? 'Profile', style: AppText.h2),
                      const Icon(Icons.keyboard_arrow_down_rounded),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        ListenableBuilder(
          listenable: billing,
          builder: (context, _) => Center(
            child: Text(_planLine, style: AppText.caption.copyWith(color: AppColors.gold)),
          ),
        ),
        const SizedBox(height: 20),
        ListenableBuilder(
          listenable: Listenable.merge([inbox, downloads]),
          builder: (context, _) => Column(
            children: [
              _tile(
                Icons.notifications_none_rounded,
                'Notifications',
                inbox.unread > 0 ? '${inbox.unread} new' : 'New arrivals & reminders',
                gradient,
                () => _open(const NotificationsScreen()),
              ),
              _tile(
                Icons.download_rounded,
                'Downloads',
                downloads.summary,
                gradient,
                () => _open(const DownloadsScreen()),
              ),
            ],
          ),
        ),
        if (_continue.isNotEmpty)
          ContinueWatchingRail(title: 'Continue Watching', items: _continue, onRemove: catalogue.removeFromHistory),
        if (_myList.isNotEmpty)
          PosterRail(title: 'My List', items: _myList, onSeeAll: () => openMeList(context, MeList.watchlist)),
        if (_history.isNotEmpty)
          PosterRail(title: 'Watch History', items: _history, onSeeAll: () => openMeList(context, MeList.history)),
        if (_recommended.isNotEmpty) PosterRail(title: _recommendedTitle, items: _recommended),
        const SizedBox(height: 12),
        _tile(
          Icons.workspace_premium_outlined,
          'Subscription',
          'Your plan, rentals and payments',
          gradient,
          () => Navigator.of(context).push(SmoothRoute(const SubscriptionScreen())),
        ),
        _tile(
          Icons.card_giftcard_rounded,
          'Refer & earn',
          'Invite friends and use your coins',
          gradient,
          () => _open(const RewardsScreen()),
        ),
        _tile(
          Icons.tv_rounded,
          'Sign in on TV',
          'Enter the code shown on your TV',
          gradient,
          () => Navigator.of(context).push(SmoothRoute(const TvSignInScreen())),
        ),
        if (billing.canPay)
          _tile(
            Icons.qr_code_rounded,
            'Pay for a TV',
            'Enter the payment code shown on a TV',
            gradient,
            () => _open(const TvPaymentScreen()),
          ),
        _tile(Icons.people_outline_rounded, 'Switch Profiles', 'Who\'s watching?', gradient, session.switchProfile),
        _tile(
          Icons.manage_accounts_outlined,
          'Account',
          'Password, parental PIN, devices',
          gradient,
          () => Navigator.of(context).push(SmoothRoute(const AccountScreen())),
        ),
        _tile(
          Icons.settings_outlined,
          'App Settings',
          'Audio, subtitles, autoplay, downloads',
          gradient,
          () => Navigator.of(context).push(SmoothRoute(const AppSettingsScreen())),
        ),
        _tile(
          Icons.help_outline_rounded,
          'Help & Support',
          'Answers, contact us, legal',
          gradient,
          () => _open(const HelpScreen()),
        ),
        _tile(Icons.logout_rounded, 'Sign Out', session.user?.handle ?? '', gradient, session.logout),
      ],
    );
  }

  void _open(Widget page) => Navigator.of(context).push(SmoothRoute<void>(page));

  /// "Premium · 4K", or that there is no plan; blank until it is known.
  String get _planLine {
    final e = billing.entitlements;
    if (e == null) return '';
    final plan = e.subscription?.plan;
    return plan == null ? 'No active plan' : [plan.name, ?plan.maxQuality].join(' · ');
  }

  Widget _tile(IconData icon, String title, String sub, Gradient g, [VoidCallback? onTap]) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 5),
    child: Pressable(
      scale: 0.98,
      onTap: onTap ?? () {},
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.stroke),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(gradient: g, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: AppColors.onGold, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.bodyStrong),
                  if (sub.isNotEmpty) Text(sub, style: AppText.caption),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    ),
  );
}
