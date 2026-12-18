import 'package:flutter/material.dart';

import '../../../core/auth/device_sign_in.dart';
import '../../../core/auth/session.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';

/// The Account tab: who is signed in, or "sign in with your phone".
class TvAccountPage extends StatelessWidget {
  const TvAccountPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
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
            const SizedBox(height: 40),
            Row(
              children: [
                TvButton(label: 'Switch profile', icon: Icons.people_alt_rounded, onSelect: session.switchProfile),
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

/// Sign-in on its own screen, opened when someone presses Play signed out.
class TvSignInScreen extends StatelessWidget {
  const TvSignInScreen({super.key});

  static Route<void> route() => PageRouteBuilder(pageBuilder: (_, _, _) => const TvSignInScreen());

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: AppColors.bg, body: TvDeviceCodeView(autofocus: true));
}

/// Shows the code from `POST /auth/device/code` and waits for the phone to approve it.
/// The QR code of the activate page comes once the backend's `verificationUrl` is a
/// public address (today it is localhost).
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
                const SizedBox(height: 32),
                Text('1.  Open the IMAXX app on your phone${url == null ? '' : ', or go to $url'}', style: TvText.h2),
                const SizedBox(height: 16),
                Text('2.  Go to Account → Sign in on TV', style: TvText.h2),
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
                TvButton(
                  label: _signIn.error == null ? 'Get a new code' : 'Try again',
                  autofocus: widget.autofocus,
                  onSelect: _signIn.start,
                ),
              ],
            ),
          ),
          Image.asset('assets/brand/logo.png', width: 360),
        ],
      ),
    );
  }
}
