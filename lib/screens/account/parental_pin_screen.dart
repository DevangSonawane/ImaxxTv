import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import '../auth/otp_screen.dart';
import '../profiles/pin_sheet.dart';

/// Asks for a new 4-digit PIN twice. Returns it, or null if cancelled.
Future<String?> createPinFlow(BuildContext context) async {
  String? first;
  final a = await askPin(
    context,
    title: 'Create a 4-digit PIN',
    subtitle: 'You\'ll use it to open locked profiles and change parental controls.',
    showForgot: false,
    verify: (p) async => first = p,
  );
  if (a == null || !context.mounted) return null;
  return askPin(
    context,
    title: 'Confirm your PIN',
    showForgot: false,
    verify: (p) async {
      if (p != first) throw ApiException('PIN_MISMATCH', 'PINs don\'t match. Try again.');
    },
  );
}

/// Parental PIN: set one, or change / remove / reset the existing one.
/// Pops with `true` when a PIN was set.
class ParentalPinScreen extends StatefulWidget {
  const ParentalPinScreen({super.key});

  @override
  State<ParentalPinScreen> createState() => _ParentalPinScreenState();
}

class _ParentalPinScreenState extends State<ParentalPinScreen> {
  bool _busy = false;

  bool get _hasPin => session.user?.hasParentalPin ?? session.profiles.accountHasPin;

  Future<void> _run(Future<void> Function() f, String done, {bool popTrue = false}) async {
    setState(() => _busy = true);
    try {
      await f();
      if (!mounted) return;
      showToast(context, done);
      if (popTrue) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setFirst() async {
    final pin = await createPinFlow(context);
    if (pin == null) return;
    await _run(() => session.setPin(pin), 'Parental PIN set', popTrue: true);
  }

  Future<void> _change() async {
    String? current;
    final ok = await askPin(context, title: 'Enter your current PIN', verify: (p) async => current = p);
    if (ok == null || !mounted) return;
    final pin = await createPinFlow(context);
    if (pin == null) return;
    await _run(() => session.setPin(pin, currentPin: current), 'PIN changed. Locked profiles are locked again.');
  }

  Future<void> _remove() async {
    final ok = await askPin(
      context,
      title: 'Enter your PIN to remove it',
      verify: (p) => session.removePin(currentPin: p),
    );
    if (ok != null && mounted) {
      showToast(context, 'Parental PIN removed');
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Parental PIN', style: AppText.h2),
      ),
      body: ListenableBuilder(
        listenable: session,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(Icons.lock_person_rounded, size: 56, color: AppColors.gold),
            const SizedBox(height: 16),
            Text(
              _hasPin ? 'Your parental PIN is on' : 'Set a parental PIN',
              style: AppText.h1,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'A 4-digit PIN protects locked profiles and stops changes to maturity ratings, kids settings and profile deletion.',
              style: AppText.body.copyWith(fontSize: 15),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (!_hasPin)
              AuthButton(label: 'Create PIN', loading: _busy, onTap: _setFirst)
            else ...[
              AuthButton(label: 'Change PIN', loading: _busy, onTap: _change),
              const SizedBox(height: 12),
              AuthButton(label: 'Remove PIN', primary: false, onTap: _busy ? null : _remove),
              const SizedBox(height: 8),
              LinkText(
                'Forgot PIN?',
                color: AppColors.textMuted,
                onTap: () => Navigator.of(context).push(SmoothRoute(const ResetPinScreen())),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Forgot PIN: emails a code, then sets a new PIN with it.
class ResetPinScreen extends StatefulWidget {
  const ResetPinScreen({super.key});

  @override
  State<ResetPinScreen> createState() => _ResetPinScreenState();
}

class _ResetPinScreenState extends State<ResetPinScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _send() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await session.forgotPin();
      if (!mounted) return;
      final nav = Navigator.of(context);
      await nav.pushReplacement(
        SmoothRoute(
          OtpScreen(
            title: 'Reset your PIN',
            destination: session.user?.email ?? 'your email',
            buttonLabel: 'Next',
            onSubmit: (otp) async {
              final pin = await createPinFlow(nav.context);
              if (pin == null) return;
              await session.setPin(pin, otp: otp);
              nav.pop();
            },
            onResend: () async {
              await session.forgotPin();
              return 60;
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = session.user?.email;
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 28),
          Text('Forgot your PIN?', style: AppText.display),
          const SizedBox(height: 12),
          Text(
            email == null
                ? 'Add an email to your account to reset your PIN.'
                : 'We\'ll send a code to $email so you can set a new PIN.',
            style: AppText.body.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 24),
          if (_error != null) ErrorBanner(_error!),
          AuthButton(label: 'Email Me a Code', loading: _loading, onTap: email == null ? null : _send),
        ],
      ),
    );
  }
}
