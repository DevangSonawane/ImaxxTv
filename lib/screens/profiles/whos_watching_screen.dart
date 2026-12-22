import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/models.dart';
import '../../core/auth/session.dart';
import '../../core/downloads/downloads.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../account/account_screen.dart';
import '../auth/auth_widgets.dart';
import '../auth/otp_screen.dart';
import '../downloads_screen.dart';
import 'edit_profile_screen.dart';
import 'pin_sheet.dart';
import 'profile_avatar.dart';

/// "Who's watching?" profile picker. The pencil switches to "Manage Profiles",
/// where tapping a profile edits it instead of opening it.
class WhosWatchingScreen extends StatefulWidget {
  const WhosWatchingScreen({super.key});

  @override
  State<WhosWatchingScreen> createState() => _WhosWatchingScreenState();
}

class _WhosWatchingScreenState extends State<WhosWatchingScreen> {
  bool _manage = false;
  String? _opening;
  String? _loadError;
  bool _hideVerify = false;

  @override
  void initState() {
    super.initState();
    if (session.profiles.profiles.isEmpty) _reload();
  }

  Future<void> _reload() async {
    setState(() => _loadError = null);
    try {
      if (session.user == null) await session.refreshUser();
      await session.loadProfiles();
    } catch (e) {
      if (mounted) setState(() => _loadError = friendlyError(e));
    }
  }

  Future<void> _open(Profile p) async {
    if (_manage) return _edit(p);
    if (_opening != null) return;
    setState(() => _opening = p.id);
    try {
      if (p.requiresPin) {
        final pin = await askPin(
          context,
          title: 'Profile Lock is on.',
          subtitle: 'Enter your PIN to access ${p.name}\'s profile.',
          verify: (pin) => session.unlockProfile(p.id, pin),
        );
        if (pin == null) return;
      }
      await session.selectProfile(p.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'PROFILE_LOCKED') {
        // Lock state changed since the list loaded; ask for the PIN and try again.
        await session.loadProfiles();
        final fresh = session.profiles.profiles.where((x) => x.id == p.id);
        if (fresh.isNotEmpty && fresh.first.requiresPin && mounted) {
          setState(() => _opening = null);
          return _open(fresh.first);
        }
      }
      if (mounted) showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _edit(Profile? p) async {
    await Navigator.of(context).push(SmoothRoute(EditProfileScreen(profile: p)));
    if (mounted) setState(() {});
  }

  Future<void> _verifyEmail() async {
    final email = session.user?.email;
    if (email == null) return;
    try {
      final resendAfter = await session.sendEmailVerification();
      if (!mounted) return;
      final nav = Navigator.of(context);
      await nav.push(
        SmoothRoute(
          OtpScreen(
            title: 'Verify your email',
            destination: email,
            resendAfter: resendAfter,
            buttonLabel: 'Verify',
            onSubmit: (otp) async {
              await session.verifyEmail(otp);
              nav.pop();
            },
            onResend: session.sendEmailVerification,
          ),
        ),
      );
      if (mounted && session.user?.emailVerified == true) showToast(context, 'Email verified');
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final state = session.profiles;
        final user = session.user;
        final needsVerify = !_hideVerify && user?.email != null && user?.emailVerified == false;
        return Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: _manage
                            ? TextButton(
                                onPressed: () => setState(() => _manage = false),
                                child: Text('Done', style: AppText.chip),
                              )
                            : null,
                      ),
                      Expanded(
                        child: Center(
                          child: _manage
                              ? Text('Manage Profiles', style: AppText.h2)
                              : Image.asset('assets/brand/wordmark_tv.png', height: 22),
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: _manage
                            ? null
                            : IconButton(
                                tooltip: 'Manage profiles',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => setState(() => _manage = true),
                              ),
                      ),
                    ],
                  ),
                ),
                if (needsVerify)
                  _VerifyBanner(onVerify: _verifyEmail, onClose: () => setState(() => _hideVerify = true)),
                Expanded(child: _body(state)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _body(ProfilesState state) {
    if (state.profiles.isEmpty) {
      if (_loadError != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!, style: AppText.body, textAlign: TextAlign.center),
                const SizedBox(height: 18),
                SizedBox(
                  width: 160,
                  child: AuthButton(label: 'Retry', onTap: _reload),
                ),
                // Downloads play without a connection.
                ListenableBuilder(
                  listenable: downloads,
                  builder: (context, _) => downloads.readyCount == 0
                      ? const SizedBox.shrink()
                      : LinkText(
                          'Watch my downloads',
                          color: AppColors.gold,
                          onTap: () => Navigator.of(context).push(SmoothRoute<void>(const DownloadsScreen())),
                        ),
                ),
                LinkText('Sign Out', color: AppColors.textMuted, onTap: session.logout),
              ],
            ),
          ),
        );
      }
      return const Center(child: CircularProgressIndicator(color: AppColors.gold));
    }

    final tiles = <Widget>[
      for (final p in state.profiles)
        _ProfileTile(
          profile: p,
          manage: _manage,
          loading: _opening == p.id,
          dimmed: _opening != null && _opening != p.id,
          onTap: () => _open(p),
        ),
      if (state.canAdd) _AddTile(onTap: () => _edit(null)),
    ];

    return RefreshIndicator(
      color: AppColors.gold,
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 32),
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              _manage ? '' : 'Who\'s Watching?',
              key: ValueKey(_manage),
              style: AppText.h1.copyWith(fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 32),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 22,
                crossAxisSpacing: 26,
                childAspectRatio: 0.68,
                children: tiles,
              ),
            ),
          ),
          if (_manage) ...[
            const SizedBox(height: 28),
            Center(
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(SmoothRoute(const AccountScreen())),
                icon: const Icon(Icons.manage_accounts_outlined, color: AppColors.textMuted),
                label: Text('Account', style: AppText.bodyStrong.copyWith(color: AppColors.textMuted)),
              ),
            ),
            Center(
              child: TextButton.icon(
                onPressed: () => session.logout(),
                icon: const Icon(Icons.logout_rounded, color: AppColors.textMuted),
                label: Text('Sign Out', style: AppText.bodyStrong.copyWith(color: AppColors.textMuted)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.manage,
    required this.loading,
    required this.dimmed,
    required this.onTap,
  });
  final Profile profile;
  final bool manage, loading, dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: dimmed ? 0.4 : 1,
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (_, c) => Stack(
                  fit: StackFit.expand,
                  children: [
                    ProfileAvatar(avatar: profile.avatar, kids: profile.isKids, size: c.maxWidth),
                    if (manage || loading)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(c.maxWidth * 0.08),
                        ),
                        child: Center(
                          child: loading
                              ? const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                                )
                              : const Icon(Icons.edit_outlined, size: 34),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              profile.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.bodyStrong.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w500),
            ),
            if (profile.isLocked)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Icon(Icons.lock_rounded, size: 16, color: AppColors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (_, c) => Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(c.maxWidth * 0.08),
                  border: Border.all(color: AppColors.strokeStrong, width: 1.5),
                ),
                child: const Icon(Icons.add_rounded, size: 52, color: AppColors.textMuted),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Add Profile',
            style: AppText.bodyStrong.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

class _VerifyBanner extends StatelessWidget {
  const _VerifyBanner({required this.onVerify, required this.onClose});
  final VoidCallback onVerify, onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          const Icon(Icons.mark_email_unread_outlined, color: AppColors.gold),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: onVerify,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Verify your email', style: AppText.bodyStrong),
                  Text('So you can always get back into your account.', style: AppText.caption),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: onVerify,
            child: Text('Verify', style: AppText.chip.copyWith(color: AppColors.gold)),
          ),
          IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: onClose),
        ],
      ),
    );
  }
}
