import 'package:flutter/material.dart';

import '../../../core/account/inbox.dart';
import '../../../core/auth/device_sign_in.dart';
import '../../../core/auth/session.dart';
import '../../../core/payments/billing.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_qr_code.dart';
import 'tv_help_screens.dart';
import 'tv_pay_screen.dart';
import 'tv_settings_page.dart';

/// The Account tab: who is signed in, or "sign in with your phone".
class TvAccountPage extends StatefulWidget {
  const TvAccountPage({super.key});

  @override
  State<TvAccountPage> createState() => _TvAccountPageState();
}

class _TvAccountPageState extends State<TvAccountPage> {
  @override
  void initState() {
    super.initState();
    // The plan may have been bought on the phone or the website meanwhile.
    if (session.user != null) billing.tryRefresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session, billing, inbox]),
    builder: (context, _) {
      final user = session.user;
      if (user == null) return const TvDeviceCodeView();
      final profile = session.activeProfile;
      return Padding(
        padding: const EdgeInsets.fromLTRB(TvSize.safeX, 40, TvSize.safeX, TvSize.safeY),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Account', style: TvText.h1),
            const SizedBox(height: 24),
            Text('Signed in as ${user.name ?? user.email ?? user.phone ?? 'you'}', style: TvText.h2),
            if (profile != null) ...[
              const SizedBox(height: 12),
              Text('Watching as ${profile.name}', style: TvText.body),
            ],
            if (billing.entitlements != null) ...[const SizedBox(height: 40), const _TvPlan()],
            const SizedBox(height: 40),
            Row(
              children: [
                TvButton(label: 'Switch profile', icon: Icons.people_alt_rounded, onSelect: session.switchProfile),
                const SizedBox(width: 20),
                TvButton(
                  label: 'Playback',
                  icon: Icons.surround_sound_rounded,
                  onSelect: () => Navigator.of(context).push(TvSettingsScreen.route()),
                ),
                const SizedBox(width: 20),
                if (profile != null) ...[
                  TvButton(
                    label: inbox.unread > 0 ? 'Notifications (${inbox.unread})' : 'Notifications',
                    icon: Icons.notifications_none_rounded,
                    onSelect: () => Navigator.of(context).push(TvInboxScreen.route()),
                  ),
                  const SizedBox(width: 20),
                ],
                TvButton(
                  label: 'Help',
                  icon: Icons.help_outline_rounded,
                  onSelect: () => Navigator.of(context).push(TvHelpScreen.route()),
                ),
                const SizedBox(width: 20),
                TvButton(label: 'Sign out', icon: Icons.logout_rounded, onSelect: session.logout),
              ],
            ),
          ],
        ),
      );
    },
  );
}

/// The account's plan. Buying and changing open the plans, paid on the phone; auto-renewal is
/// cancelled on the phone or the website.
class _TvPlan extends StatelessWidget {
  const _TvPlan();

  @override
  Widget build(BuildContext context) {
    final sub = billing.subscription, next = billing.upcoming;
    final ends = sub?.endsAt;
    return Container(
      width: 900,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(sub == null ? 'No active plan' : '${sub.plan.name} plan', style: TvText.h2),
          if (ends != null) ...[
            const SizedBox(height: 8),
            Text(
              '${sub!.autoRenew ? 'Renews on' : 'Watch until'} ${shortDate(ends, alwaysYear: true)}',
              style: TvText.body,
            ),
          ],
          if (next != null) ...[
            const SizedBox(height: 8),
            Text(next.line, style: TvText.bodyStrong.copyWith(color: AppColors.gold)),
          ],
          const SizedBox(height: 8),
          Text(
            sub != null && !sub.isSelfServe
                ? 'This plan was given by support. Contact support to change it.'
                : sub == null
                ? 'Choose a plan here and pay on your phone.'
                : 'To cancel it, open the IMAXX app on your phone: My Space → Subscription',
            style: TvText.body,
          ),
          // Nothing to change while a change is waiting, or on a plan from support.
          if (sub == null || (sub.isSelfServe && next == null)) ...[
            const SizedBox(height: 24),
            TvButton(
              label: sub == null ? 'Choose a plan' : 'Change plan',
              icon: Icons.workspace_premium_outlined,
              onSelect: () => Navigator.of(context).push(TvPlansScreen.route()),
            ),
          ],
        ],
      ),
    );
  }
}

/// Sign-in on its own screen, opened when someone presses Play signed out.
class TvSignInScreen extends StatelessWidget {
  const TvSignInScreen({super.key});

  static Route<void> route() => PageRouteBuilder(pageBuilder: (_, _, _) => const TvSignInScreen());

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: AppColors.bg, body: TvDeviceCodeView(autofocus: true));
}

/// Shows the code from `POST /auth/device/code` and waits for the phone to approve it.
/// The QR code of the activate page shows once the backend's `verificationUrlComplete` is
/// a public address (today it is localhost).
class TvDeviceCodeView extends StatefulWidget {
  const TvDeviceCodeView({super.key, this.autofocus = false});
  final bool autofocus;

  @override
  State<TvDeviceCodeView> createState() => _TvDeviceCodeViewState();
}

class _TvDeviceCodeViewState extends State<TvDeviceCodeView> {
  late final DeviceSignIn _signIn = DeviceSignIn(session);

  @override
  void initState() {
    super.initState();
    _signIn.addListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    // Approved: the app swaps to "Who's watching" under this route.
    if (_signIn.approved) return Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {});
  }

  @override
  void dispose() {
    _signIn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _signIn.code;
    final url = code?.publicUrl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(TvSize.safeX, 40, TvSize.safeX, TvSize.safeY),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Sign in with your phone', style: TvText.display.copyWith(fontSize: 56)),
                if (session.expiredReason != null) ...[
                  const SizedBox(height: 16),
                  Text(session.expiredReason!, style: TvText.bodyStrong.copyWith(color: AppColors.live)),
                ],
                const SizedBox(height: 32),
                Text('1.  Open the IMAXX app on your phone${url == null ? '' : ', or go to $url'}', style: TvText.h2),
                const SizedBox(height: 16),
                Text('2.  Go to My Space → Sign in on TV', style: TvText.h2),
                const SizedBox(height: 16),
                Text('3.  Enter this code', style: TvText.h2),
                const SizedBox(height: 40),
                if (_signIn.error != null)
                  Text(_signIn.error!, style: TvText.bodyStrong.copyWith(color: AppColors.live))
                else if (code == null)
                  const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator(color: AppColors.gold)),
                  )
                else
                  Row(
                    children: [
                      for (final c in code.userCode.split(''))
                        c == '-'
                            ? Padding(
                                padding: const EdgeInsets.only(right: 14),
                                child: Text('–', style: TvText.display.copyWith(color: AppColors.gold)),
                              )
                            : Container(
                                width: 88,
                                height: 112,
                                margin: const EdgeInsets.only(right: 14),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppColors.gold, width: 3),
                                ),
                                child: Text(c, style: TvText.display.copyWith(color: AppColors.gold)),
                              ),
                    ],
                  ),
                const SizedBox(height: 40),
                Row(
                  children: [
                    TvButton(
                      label: _signIn.error == null ? 'Get a new code' : 'Try again',
                      autofocus: widget.autofocus,
                      onSelect: _signIn.start,
                    ),
                    const SizedBox(width: 20),
                    TvButton(label: 'Help', onSelect: () => Navigator.of(context).push(TvHelpScreen.route())),
                  ],
                ),
              ],
            ),
          ),
          TvQrCode(url: code?.qrUrl, caption: 'Or scan to sign in'),
        ],
      ),
    );
  }
}
