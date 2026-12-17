import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'auth_widgets.dart';
import 'otp_screen.dart';

/// Forgot password, 3 screens: email → code → new password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.prefill});
  final String? prefill;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.prefill);
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!isEmail(email)) return setState(() => _error = 'Enter a valid email address.');
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await session.forgotPassword(email);
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.push(
        SmoothRoute(
          OtpScreen(
            title: 'Enter the code',
            destination: email,
            onSubmit: (otp) async {
              final token = await session.verifyResetOtp(email, otp);
              nav.push(SmoothRoute(NewPasswordScreen(resetToken: token, email: email)));
            },
            onResend: () async {
              await session.forgotPassword(email);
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
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 28),
          Text('Forgot password?', style: AppText.display),
          const SizedBox(height: 12),
          Text(
            'Enter the email on your account and we\'ll send you a code to reset your password.',
            style: AppText.body.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 24),
          if (_error != null) ErrorBanner(_error!),
          AuthField(
            controller: _email,
            label: 'Email',
            autofocus: widget.prefill == null,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 6),
          AuthButton(label: 'Email Me', loading: _loading, onTap: _send),
          const SizedBox(height: 18),
          Text(
            'Signed up with a phone number only? Password reset by SMS isn\'t available yet — use a sign-in code with your email, or contact support.',
            style: AppText.caption.copyWith(color: AppColors.textDim),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, required this.resetToken, required this.email});
  final String resetToken, email;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error, _pwError, _confirmError;

  @override
  void dispose() {
    _pw.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _pwError = passwordProblem(_pw.text);
      _confirmError = _pw.text == _confirm.text ? null : 'Passwords don\'t match.';
      _error = null;
    });
    if (_pwError != null || _confirmError != null) return;
    setState(() => _loading = true);
    try {
      await session.resetPassword(widget.resetToken, _pw.text);
      if (!mounted) return;
      // Back to the sign-in screen with a confirmation.
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((r) => r.settings.name == signInRouteName || r.isFirst);
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.surfaceHigh,
          content: Text('Password changed. Sign in with your new password.', style: AppText.bodyStrong),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.code == 'RESET_TOKEN_INVALID') {
        // Token expired: restart from step 1.
        Navigator.of(context).popUntil((r) => r.settings.name == signInRouteName || r.isFirst);
        showToast(context, friendlyError(e));
        return;
      }
      setState(() => _error = friendlyError(e));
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
          const SizedBox(height: 28),
          Text('Create a new password', style: AppText.display),
          const SizedBox(height: 12),
          Text(
            'For ${widget.email}. You\'ll be signed out on every device.',
            style: AppText.body.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 24),
          if (_error != null) ErrorBanner(_error!),
          AuthField(
            controller: _pw,
            label: 'New password',
            password: true,
            autofocus: true,
            autofillHints: const [AutofillHints.newPassword],
            helper: 'At least 8 characters, with a letter and a number.',
            errorText: _pwError,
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
          AuthButton(label: 'Save Password', loading: _loading, onTap: _save),
        ],
      ),
    );
  }
}

/// Route name the sign-in screen is pushed with, so later steps can pop back to it.
const signInRouteName = '/sign-in';
