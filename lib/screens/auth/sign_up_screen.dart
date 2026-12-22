import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../help/page_screen.dart';
import 'auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'google_button.dart';
import 'sign_in_screen.dart';

/// Create an account with a password. Email, phone, or both.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key, this.prefillEmail});
  final String? prefillEmail;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  late final _email = TextEditingController(text: widget.prefillEmail);
  final _phone = TextEditingController();
  final _pw = TextEditingController();
  bool _loading = false;
  String? _error, _errorCode;
  Map<String, String> _field = {};

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _pw]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _create() async {
    final email = _email.text.trim(), phone = _phone.text.trim();
    final f = <String, String>{};
    if (_name.text.trim().isEmpty) f['name'] = 'Enter your name.';
    if (email.isEmpty && phone.isEmpty) f['email'] = 'Enter an email or a phone number.';
    if (email.isNotEmpty && !isEmail(email)) f['email'] = 'Enter a valid email address.';
    if (phone.isNotEmpty && !isPhone(phone)) f['phone'] = 'Enter a 10-digit Indian mobile number.';
    final pw = passwordProblem(_pw.text);
    if (pw != null) f['password'] = pw;
    setState(() {
      _field = f;
      _error = null;
    });
    if (f.isNotEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await session.register(name: _name.text, email: email, phone: phone, password: _pw.text);
      // The app gate moves on to "Who's watching"; it prompts for email verification.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _errorCode = e is ApiException ? e.code : null;
        if (e is ApiException && e.code == 'VALIDATION_ERROR') _field = e.fieldErrors;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      action: TextButton(
        onPressed: () =>
            Navigator.of(context).pushReplacement(SmoothRoute(const SignInScreen(), name: signInRouteName)),
        child: Text('Sign In', style: AppText.chip),
      ),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 20),
            Text('Create your account', style: AppText.display),
            const SizedBox(height: 10),
            Text(
              'Just a few more steps and you\'re done. We hate paperwork, too.',
              style: AppText.body.copyWith(fontSize: 15),
            ),
            const SizedBox(height: 24),
            if (_error != null && _errorCode != 'VALIDATION_ERROR')
              ErrorBanner(
                _error!,
                action: (_errorCode == 'EMAIL_TAKEN' || _errorCode == 'PHONE_TAKEN')
                    ? LinkText(
                        'Sign in instead',
                        color: AppColors.gold,
                        onTap: () => Navigator.of(context).pushReplacement(
                          SmoothRoute(
                            SignInScreen(
                              prefill: _errorCode == 'EMAIL_TAKEN' ? _email.text.trim() : _phone.text.trim(),
                            ),
                            name: signInRouteName,
                          ),
                        ),
                      )
                    : null,
              ),
            AuthField(
              controller: _name,
              label: 'Full name',
              keyboardType: TextInputType.name,
              autofillHints: const [AutofillHints.name],
              errorText: _field['name'],
            ),
            AuthField(
              controller: _email,
              label: 'Email',
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              errorText: _field['email'],
            ),
            AuthField(
              controller: _phone,
              label: 'Mobile number (optional)',
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              errorText: _field['phone'],
              helper: 'Add an email, a phone number, or both.',
            ),
            AuthField(
              controller: _pw,
              label: 'Create a password',
              password: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => _create(),
              errorText: _field['password'],
              helper: 'At least 8 characters, with a letter and a number.',
            ),
            const SizedBox(height: 6),
            AuthButton(label: 'Create Account', loading: _loading, onTap: _create),
            const SizedBox(height: 14),
            Center(child: Text('OR', style: AppText.caption)),
            const SizedBox(height: 14),
            AuthButton(
              label: 'Sign Up with an Email Code',
              primary: false,
              onTap: () => Navigator.of(context).push(
                SmoothRoute(SignInCodeScreen(signUp: true, prefill: isEmail(_email.text) ? _email.text.trim() : null)),
              ),
            ),
            GoogleButton(
              onError: (e) => setState(() {
                _error = e == null ? null : googleError(e);
                _errorCode = e is ApiException ? e.code : null;
              }),
            ),
            const SizedBox(height: 20),
            const LegalLine(lead: 'By creating an account you agree to the'),
          ],
        ),
      ),
    );
  }
}
