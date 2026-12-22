import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'google_button.dart';
import 'otp_screen.dart';
import 'sign_up_screen.dart';

/// Email/phone + password, with "Use a sign-in code" as the passwordless path.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.prefill});
  final String? prefill;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late final _id = TextEditingController(text: widget.prefill);
  final _pw = TextEditingController();
  bool _loading = false;
  String? _error, _errorCode, _idError, _pwError;

  @override
  void initState() {
    super.initState();
    _error = session.expiredReason;
  }

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final id = _id.text.trim();
    setState(() {
      _idError = (isEmail(id) || isPhone(id)) ? null : 'Enter a valid email or 10-digit phone number.';
      _pwError = _pw.text.isEmpty ? 'Enter your password.' : null;
      _error = null;
    });
    if (_idError != null || _pwError != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await session.login(identifier: id, password: _pw.text);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = friendlyError(e);
          _errorCode = e is ApiException ? e.code : null;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _useCode() => Navigator.of(context).push(SmoothRoute(SignInCodeScreen(prefill: _emailOrNull())));

  String? _emailOrNull() => isEmail(_id.text) ? _id.text.trim() : null;

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 28),
            Text('Sign In', style: AppText.display),
            const SizedBox(height: 24),
            if (_error != null)
              ErrorBanner(
                _error!,
                action: switch (_errorCode) {
                  'ACCOUNT_DELETION_PENDING' => LinkText(
                    'Restore my account',
                    color: AppColors.gold,
                    onTap: () => Navigator.of(context).push(SmoothRoute(RecoverScreen(prefill: _emailOrNull()))),
                  ),
                  'INVALID_CREDENTIALS' => LinkText(
                    'Use a sign-in code instead',
                    color: AppColors.gold,
                    onTap: _useCode,
                  ),
                  _ => null,
                },
              ),
            AuthField(
              controller: _id,
              label: 'Email or phone number',
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email, AutofillHints.telephoneNumber],
              errorText: _idError,
            ),
            AuthField(
              controller: _pw,
              label: 'Password',
              password: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _signIn(),
              errorText: _pwError,
            ),
            const SizedBox(height: 6),
            AuthButton(label: 'Sign In', loading: _loading, onTap: _signIn),
            const SizedBox(height: 14),
            Center(child: Text('OR', style: AppText.caption)),
            const SizedBox(height: 14),
            AuthButton(label: 'Use a Sign-In Code', primary: false, onTap: _useCode),
            GoogleButton(
              onError: (e) => setState(() {
                _error = e == null ? null : googleError(e);
                _errorCode = e is ApiException ? e.code : null;
              }),
            ),
            const SizedBox(height: 14),
            LinkText(
              'Forgot password?',
              onTap: () => Navigator.of(context).push(SmoothRoute(ForgotPasswordScreen(prefill: _emailOrNull()))),
            ),
            const SizedBox(height: 22),
            Text.rich(
              TextSpan(
                style: AppText.body,
                children: [
                  const TextSpan(text: 'New to IMAXX TV? '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).pushReplacement(SmoothRoute(const SignUpScreen())),
                      child: Text('Sign up now.', style: AppText.bodyStrong),
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Step 1 of passwordless sign-in: ask for the email, then send the code.
/// New emails are signed up automatically by the API.
class SignInCodeScreen extends StatefulWidget {
  const SignInCodeScreen({super.key, this.prefill, this.signUp = false});
  final String? prefill;

  /// Copy for the "Get started" path.
  final bool signUp;

  @override
  State<SignInCodeScreen> createState() => _SignInCodeScreenState();
}

class _SignInCodeScreenState extends State<SignInCodeScreen> {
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
      final resendAfter = await session.sendOtp(email);
      if (!mounted) return;
      Navigator.of(context).push(
        SmoothRoute(
          OtpScreen(
            title: 'Enter your sign-in code',
            destination: email,
            resendAfter: resendAfter,
            buttonLabel: 'Sign In',
            onSubmit: (otp) => session.verifyOtp(email, otp),
            onResend: () => session.resendOtp(email),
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
          Text(widget.signUp ? 'Ready to watch?' : 'Get a sign-in code', style: AppText.display),
          const SizedBox(height: 12),
          Text(
            widget.signUp
                ? 'Enter your email to create or sign in to your account. We\'ll email you a code — no password needed.'
                : 'We\'ll email you a 6-digit code to sign in. No password needed.',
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
            autofillHints: const [AutofillHints.email],
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 6),
          AuthButton(label: widget.signUp ? 'Get Started' : 'Send Code', loading: _loading, onTap: _send),
        ],
      ),
    );
  }
}

/// Restores an account pending deletion (or locks out other devices): email → code.
class RecoverScreen extends StatefulWidget {
  const RecoverScreen({super.key, this.prefill});
  final String? prefill;

  @override
  State<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends State<RecoverScreen> {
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resendAfter = await session.sendRecovery(email);
      if (!mounted) return;
      Navigator.of(context).push(
        SmoothRoute(
          OtpScreen(
            title: 'Recover your account',
            destination: email,
            resendAfter: resendAfter,
            buttonLabel: 'Recover Account',
            onSubmit: (otp) => session.verifyRecovery(email, otp),
            onResend: () => session.sendRecovery(email),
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
          Text('Recover your account', style: AppText.display),
          const SizedBox(height: 12),
          Text(
            'We\'ll email you a code. Recovering restores an account scheduled for deletion and signs out every other device.',
            style: AppText.body.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 24),
          if (_error != null) ErrorBanner(_error!),
          AuthField(
            controller: _email,
            label: 'Email',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 6),
          AuthButton(label: 'Send Code', loading: _loading, onTap: _send),
        ],
      ),
    );
  }
}
