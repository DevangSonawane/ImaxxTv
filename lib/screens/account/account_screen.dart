import 'package:flutter/material.dart';

import '../../core/auth/models.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import '../auth/otp_screen.dart';
import 'edit_account_screen.dart';
import 'parental_pin_screen.dart';

/// Account: membership details, security, devices, TV sign-in, sign out.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  Future<void> _verifyEmail(BuildContext context) async {
    final email = session.user?.email;
    if (email == null) return;
    try {
      final resendAfter = await session.sendEmailVerification();
      if (!context.mounted) return;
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
    } catch (e) {
      if (context.mounted) showToast(context, friendlyError(e));
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Delete your account?', style: AppText.h2),
        content: Text(
          'You\'ll be signed out everywhere. You can restore the account within 30 days using account recovery; after that it\'s deleted for good.',
          style: AppText.body,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.live)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await session.deleteAccount();
    } catch (e) {
      if (context.mounted) showToast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Account', style: AppText.h2),
      ),
      body: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final u = session.user;
          return RefreshIndicator(
            color: AppColors.gold,
            onRefresh: () => session.refreshUser().catchError((_) => u!),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                _Group(
                  title: 'Membership',
                  children: [
                    if (u?.name != null) _Row(icon: Icons.person_outline_rounded, title: u!.name!),
                    if (u?.email != null)
                      _Row(
                        icon: Icons.email_outlined,
                        title: u!.email!,
                        subtitle: u.emailVerified ? 'Verified' : 'Not verified · tap to verify',
                        subtitleColor: u.emailVerified ? AppColors.textMuted : AppColors.gold,
                        onTap: u.emailVerified ? null : () => _verifyEmail(context),
                      ),
                    if (u?.phone != null) _Row(icon: Icons.phone_iphone_rounded, title: u!.phone!),
                    if (u != null)
                      _Row(
                        icon: Icons.edit_outlined,
                        title: 'Edit my details',
                        subtitle: 'Name, number, language, notifications',
                        onTap: () => Navigator.of(context).push(SmoothRoute(const EditAccountScreen())),
                      ),
                  ],
                ),
                _Group(
                  title: 'Security',
                  children: [
                    _Row(
                      icon: Icons.password_rounded,
                      title: (u?.hasPassword ?? false) ? 'Change password' : 'Add a password',
                      onTap: () => Navigator.of(context).push(SmoothRoute(const ChangePasswordScreen())),
                    ),
                    _Row(
                      icon: Icons.lock_person_outlined,
                      title: 'Parental PIN',
                      subtitle: (u?.hasParentalPin ?? false) ? 'On' : 'Off',
                      onTap: () => Navigator.of(context).push(SmoothRoute(const ParentalPinScreen())),
                    ),
                    _Row(
                      icon: Icons.devices_rounded,
                      title: 'Manage devices',
                      subtitle: 'See where you\'re signed in',
                      onTap: () => Navigator.of(context).push(SmoothRoute(const DevicesScreen())),
                    ),
                    _Row(
                      icon: Icons.tv_rounded,
                      title: 'Sign in on TV',
                      subtitle: 'Enter the code shown on your TV',
                      onTap: () => Navigator.of(context).push(SmoothRoute(const TvSignInScreen())),
                    ),
                  ],
                ),
                _Group(
                  children: [
                    _Row(icon: Icons.logout_rounded, title: 'Sign out', onTap: session.logout),
                    _Row(
                      icon: Icons.delete_forever_outlined,
                      title: 'Delete account',
                      titleColor: AppColors.live,
                      onTap: () => _deleteAccount(context),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              title!.toUpperCase(),
              style: AppText.label.copyWith(color: AppColors.textDim, letterSpacing: 1),
            ),
          ),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 52, color: AppColors.stroke),
                children[i],
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, this.subtitle, this.onTap, this.titleColor, this.subtitleColor});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? titleColor, subtitleColor;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: Icon(icon, color: titleColor ?? AppColors.textMuted),
    title: Text(title, style: AppText.bodyStrong.copyWith(color: titleColor)),
    subtitle: subtitle == null ? null : Text(subtitle!, style: AppText.caption.copyWith(color: subtitleColor)),
    trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
  );
}

// ------------------------------------------------------------------ password

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController(), _new = TextEditingController(), _confirm = TextEditingController();
  bool _loading = false;
  String? _error, _newError, _confirmError, _currentError;
  final bool _hasPassword = session.user?.hasPassword ?? false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _currentError = _hasPassword && _current.text.isEmpty ? 'Enter your current password.' : null;
      _newError = passwordProblem(_new.text);
      _confirmError = _new.text == _confirm.text ? null : 'Passwords don\'t match.';
      _error = null;
    });
    if (_currentError != null || _newError != null || _confirmError != null) return;
    setState(() => _loading = true);
    try {
      await session.changePassword(currentPassword: _hasPassword ? _current.text : null, newPassword: _new.text);
      if (!mounted) return;
      showToast(context, 'Password saved. Other devices were signed out.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Text(_hasPassword ? 'Change password' : 'Add a password', style: AppText.display),
          const SizedBox(height: 10),
          Text('Other devices will be signed out.', style: AppText.body.copyWith(fontSize: 15)),
          const SizedBox(height: 24),
          if (_error != null) ErrorBanner(_error!),
          if (_hasPassword)
            AuthField(controller: _current, label: 'Current password', password: true, errorText: _currentError),
          AuthField(
            controller: _new,
            label: 'New password',
            password: true,
            helper: 'At least 8 characters, with a letter and a number.',
            errorText: _newError,
          ),
          AuthField(
            controller: _confirm,
            label: 'Confirm new password',
            password: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            errorText: _confirmError,
          ),
          const SizedBox(height: 6),
          AuthButton(label: 'Save', loading: _loading, onTap: _save),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ devices

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  late Future<List<Device>> _future = session.devices();

  static IconData _icon(String platform) => switch (platform) {
    'android_tv' || 'fire_tv' || 'jio_stb' || 'tizen' || 'webos' || 'vidaa' || 'tvos' || 'roku' => Icons.tv_rounded,
    'web' => Icons.laptop_mac_rounded,
    'ios' => Icons.phone_iphone_rounded,
    _ => Icons.phone_android_rounded,
  };

  static String _ago(DateTime? t) {
    if (t == null) return '';
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 2) return 'Active now';
    if (d.inHours < 1) return 'Active ${d.inMinutes} min ago';
    if (d.inDays < 1) return 'Active ${d.inHours} h ago';
    return 'Active ${d.inDays} d ago';
  }

  Future<void> _remove(Device d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          d.isCurrent ? 'Sign out of this device?' : 'Sign out ${d.deviceName ?? 'this device'}?',
          style: AppText.h2,
        ),
        content: Text('It will be signed out right away.', style: AppText.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await session.removeDevice(d.id);
      if (mounted) setState(() => _future = session.devices());
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Manage devices', style: AppText.h2),
      ),
      body: FutureBuilder<List<Device>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(friendlyError(snap.error!), style: AppText.body),
                  TextButton(onPressed: () => setState(() => _future = session.devices()), child: const Text('Retry')),
                ],
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppColors.gold));
          final list = snap.data!;
          return RefreshIndicator(
            color: AppColors.gold,
            onRefresh: () async {
              final f = session.devices();
              setState(() => _future = f);
              await f;
            },
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final d = list[i];
                return Container(
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: Icon(_icon(d.platform), color: AppColors.textMuted),
                    title: Row(
                      children: [
                        Flexible(child: Text(d.deviceName ?? d.platform, style: AppText.bodyStrong)),
                        if (d.isCurrent) ...[
                          const SizedBox(width: 8),
                          Text('This device', style: AppText.caption.copyWith(color: AppColors.gold)),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      [
                        _ago(d.lastSeenAt),
                        if (d.appVersion != null) 'v${d.appVersion}',
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: AppText.caption,
                    ),
                    trailing: TextButton(
                      onPressed: () => _remove(d),
                      child: Text('Sign out', style: AppText.chip.copyWith(color: AppColors.textMuted)),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ TV sign-in

/// Approves a TV's sign-in code from this phone.
class TvSignInScreen extends StatefulWidget {
  const TvSignInScreen({super.key, this.code});
  final String? code;

  @override
  State<TvSignInScreen> createState() => _TvSignInScreenState();
}

class _TvSignInScreenState extends State<TvSignInScreen> {
  late final _code = TextEditingController(text: widget.code);
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    final code = _code.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (code.length < 8) return setState(() => _error = 'Enter the 8-character code shown on your TV.');
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await session.approveTvCode(code);
      if (!mounted) return;
      showToast(context, 'Signed in on ${r['deviceName'] ?? 'your TV'}');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          const Icon(Icons.tv_rounded, size: 56, color: AppColors.gold),
          const SizedBox(height: 16),
          Text('Sign in on your TV', style: AppText.display, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Text(
            'Open IMAXX TV on your TV and enter the code it shows.',
            style: AppText.body.copyWith(fontSize: 15),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          if (_error != null) ErrorBanner(_error!),
          AuthField(
            controller: _code,
            label: 'TV code (e.g. K7QM-3XPA)',
            autofocus: widget.code == null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _approve(),
          ),
          const SizedBox(height: 6),
          AuthButton(label: 'Sign In TV', loading: _loading, onTap: _approve),
        ],
      ),
    );
  }
}
