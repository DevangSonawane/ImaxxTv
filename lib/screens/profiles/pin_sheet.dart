import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../account/parental_pin_screen.dart';
import '../auth/auth_widgets.dart';

/// Full-screen "Enter your PIN" step. [verify] runs with the 4 digits; throw to show
/// an error and let the user retry. Returns the PIN that worked, or null if cancelled.
Future<String?> askPin(
  BuildContext context, {
  String title = 'Enter your PIN',
  String? subtitle,
  required Future<void> Function(String pin) verify,
  bool showForgot = true,
}) {
  return Navigator.of(context)
      .push<String>(SmoothRoute(_PinScreen(title: title, subtitle: subtitle, verify: verify, showForgot: showForgot)));
}

/// Runs [call] without a PIN; if the API answers `PIN_REQUIRED`, asks for the PIN
/// and retries with it. Returns null if the user cancels.
Future<T?> withParentalPin<T>(BuildContext context, Future<T> Function(String? pin) call, {String? reason}) async {
  try {
    return await call(null);
  } on ApiException catch (e) {
    if (e.code != 'PIN_REQUIRED' || !context.mounted) rethrow;
    T? result;
    final pin = await askPin(
      context,
      title: 'Enter your parental PIN',
      subtitle: reason ?? 'Your parental PIN is needed to make this change.',
      verify: (pin) async => result = await call(pin),
    );
    return pin == null ? null : result;
  }
}

class _PinScreen extends StatefulWidget {
  const _PinScreen({required this.title, this.subtitle, required this.verify, required this.showForgot});
  final String title;
  final String? subtitle;
  final Future<void> Function(String pin) verify;
  final bool showForgot;

  @override
  State<_PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<_PinScreen> {
  final _c = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _submit(String pin) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.verify(pin);
      if (mounted) Navigator.of(context).pop(pin);
    } catch (e) {
      if (!mounted) return;
      _c.clear();
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const SizedBox(height: 32),
              const Icon(Icons.lock_rounded, size: 36, color: AppColors.gold),
              const SizedBox(height: 18),
              Text(widget.title, style: AppText.h1, textAlign: TextAlign.center),
              if (widget.subtitle != null) ...[
                const SizedBox(height: 10),
                Text(widget.subtitle!, style: AppText.body.copyWith(fontSize: 15), textAlign: TextAlign.center),
              ],
              const SizedBox(height: 32),
              SizedBox(
                width: 260,
                child: OtpInput(
                  controller: _c,
                  length: 4,
                  obscure: true,
                  boxWidth: 56,
                  error: _error != null,
                  onCompleted: _submit,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 44,
                child: _loading
                    ? const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.gold),
                        ),
                      )
                    : _error != null
                    ? Text(
                        _error!,
                        style: AppText.bodyStrong.copyWith(color: const Color(0xFFE87C03)),
                        textAlign: TextAlign.center,
                      )
                    : null,
              ),
              if (widget.showForgot)
                LinkText(
                  'Forgot PIN?',
                  color: AppColors.textMuted,
                  onTap: () => Navigator.of(context).push(SmoothRoute(const ResetPinScreen())),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
