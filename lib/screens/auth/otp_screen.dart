import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../theme/app_theme.dart';
import 'auth_widgets.dart';

/// Generic "enter the 6-digit code" step, used by sign-in codes, password reset,
/// account recovery and email verification.
class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.title,
    required this.destination,
    required this.onSubmit,
    required this.onResend,
    this.resendAfter = 60,
    this.buttonLabel = 'Continue',
    this.footer,
  });

  final String title;

  /// Where the code was sent, shown in bold.
  final String destination;

  /// Verifies the code. Throw [ApiException] to show an error.
  final Future<void> Function(String otp) onSubmit;
  final Future<int> Function() onResend;
  final int resendAfter;
  final String buttonLabel;
  final Widget? footer;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _code = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _code.addListener(() {
      if (_error != null && _code.text.length < 6) setState(() => _error = null);
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.length != 6 || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_code.text);
    } catch (e) {
      if (!mounted) return;
      final burnt = e is ApiException && (e.code == 'OTP_EXPIRED' || e.code == 'OTP_ATTEMPTS_EXCEEDED');
      setState(() => _error = friendlyError(e));
      if (burnt || e is ApiException && e.code == 'OTP_INVALID') _code.clear();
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
          const SizedBox(height: 12),
          Text(widget.title, style: AppText.display),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              style: AppText.body.copyWith(fontSize: 15),
              children: [
                const TextSpan(text: 'We sent a 6-digit code to '),
                TextSpan(text: widget.destination, style: AppText.bodyStrong.copyWith(fontSize: 15)),
                const TextSpan(text: '. It expires in 5 minutes.'),
              ],
            ),
          ),
          const SizedBox(height: 28),
          if (_error != null) ErrorBanner(_error!),
          OtpInput(controller: _code, error: _error != null, onCompleted: (_) => _submit()),
          const SizedBox(height: 24),
          AuthButton(label: widget.buttonLabel, loading: _loading, onTap: _submit),
          const SizedBox(height: 8),
          ResendTimer(seconds: widget.resendAfter, onResend: widget.onResend),
          Text(
            'Didn\'t get it? Check your spam folder.',
            style: AppText.caption.copyWith(color: AppColors.textDim),
            textAlign: TextAlign.center,
          ),
          if (widget.footer != null) ...[const SizedBox(height: 16), widget.footer!],
        ],
      ),
    );
  }
}
