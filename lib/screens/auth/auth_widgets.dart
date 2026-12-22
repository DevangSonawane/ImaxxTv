import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/account/rewards.dart';
import '../../core/api/api_client.dart';
import '../../core/payments/payment_errors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Black page with the Netflix-style top bar: back arrow, centred wordmark, optional action.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.child, this.action, this.showBack = true, this.scroll = true});
  final Widget child;
  final Widget? action;
  final bool showBack;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final canPop = showBack && Navigator.of(context).canPop();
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
                    width: 56,
                    child: canPop
                        ? IconButton(
                            icon: const Icon(Icons.arrow_back_rounded),
                            onPressed: () => Navigator.of(context).maybePop(),
                          )
                        : null,
                  ),
                  Expanded(child: Center(child: Image.asset('assets/brand/wordmark_tv.png', height: 22))),
                  SizedBox(width: 56, child: action),
                ],
              ),
            ),
            Expanded(
              child: scroll
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Center(
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: child),
                      ),
                    )
                  : child,
            ),
          ],
        ),
      ),
    );
  }
}

/// Filled field with a floating label, like Netflix's sign-in inputs.
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    this.password = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.errorText,
    this.autofillHints,
    this.autofocus = false,
    this.helper,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String label;
  final bool password;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;
  final Iterable<String>? autofillHints;
  final bool autofocus;
  final String? helper;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    final error = widget.errorText;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: c, width: w),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: widget.controller,
        obscureText: widget.password && _obscure,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        onSubmitted: widget.onSubmitted,
        autofillHints: widget.autofillHints,
        autofocus: widget.autofocus,
        autocorrect: false,
        enableSuggestions: !widget.password,
        inputFormatters: widget.inputFormatters,
        style: AppText.bodyStrong.copyWith(fontSize: 16, fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          labelText: widget.label,
          labelStyle: AppText.body.copyWith(fontSize: 15),
          floatingLabelStyle: AppText.caption.copyWith(color: AppColors.textMuted),
          helperText: error == null ? widget.helper : null,
          helperStyle: AppText.caption.copyWith(color: AppColors.textDim),
          helperMaxLines: 2,
          errorText: error,
          errorStyle: AppText.caption.copyWith(color: const Color(0xFFE87C03)),
          errorMaxLines: 2,
          filled: true,
          fillColor: const Color(0xFF2A2A2E),
          contentPadding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
          border: border(Colors.transparent),
          enabledBorder: border(Colors.transparent),
          focusedBorder: border(AppColors.textMuted),
          errorBorder: border(const Color(0xFFE87C03)),
          focusedErrorBorder: border(const Color(0xFFE87C03), 1.4),
          suffixIcon: widget.password
              ? TextButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  child: Text(
                    _obscure ? 'SHOW' : 'HIDE',
                    style: AppText.label.copyWith(color: AppColors.textMuted, fontSize: 12),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// Full-width button with a spinner while [loading].
class AuthButton extends StatelessWidget {
  const AuthButton({super.key, required this.label, this.onTap, this.loading = false, this.primary = true});
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    final fg = primary ? AppColors.onGold : AppColors.text;
    return Pressable(
      scale: 0.98,
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: onTap == null ? 0.45 : 1,
        child: Container(
          height: 50,
          decoration: BoxDecoration(
            gradient: primary ? AppColors.goldGradient : null,
            color: primary ? null : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: loading
              ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
              : Text(label, style: AppText.button.copyWith(color: fg)),
        ),
      ),
    );
  }
}

/// Netflix's orange-bordered error box.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key, this.action});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 18),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: const Color(0xFFE87C03).withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: const Color(0xFFE87C03).withValues(alpha: 0.7)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: AppText.bodyStrong.copyWith(fontWeight: FontWeight.w500)),
        if (action != null) ...[const SizedBox(height: 6), action!],
      ],
    ),
  );
}

class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, this.onTap, this.bold = true, this.color = AppColors.text});
  final String text;
  final VoidCallback? onTap;
  final bool bold;
  final Color color;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: (bold ? AppText.bodyStrong : AppText.body).copyWith(color: color),
        textAlign: TextAlign.center,
      ),
    ),
  );
}

/// Turns an API error into the line the user sees. Branches on `code`, never on message.
String friendlyError(Object e) {
  final payment = paymentError(e);
  if (payment != null) return payment;
  if (e is! ApiException) return 'Something went wrong. Please try again.';
  final referral = referralError(e);
  if (referral != null) return referral;
  switch (e.code) {
    case 'INVALID_CREDENTIALS':
      return 'Incorrect email/phone or password. Please try again or use a sign-in code.';
    case 'OTP_INVALID':
      final left = e.attemptsLeft;
      return left == null ? 'Incorrect code.' : 'Incorrect code. $left ${left == 1 ? 'try' : 'tries'} left.';
    case 'OTP_EXPIRED':
      return 'That code has expired. Send a new one.';
    case 'OTP_ATTEMPTS_EXCEEDED':
      return 'Too many wrong tries. Send a new code.';
    case 'OTP_NOT_REQUESTED':
      return 'Request a code first.';
    case 'OTP_COOLDOWN':
    case 'RATE_LIMITED':
      final s = e.retryAfter;
      return s == null ? 'Too many attempts. Try again in a bit.' : 'Too many attempts. Try again in ${_dur(s)}.';
    case 'EMAIL_TAKEN':
      return 'An account with this email already exists. Sign in instead.';
    case 'PHONE_TAKEN':
      return 'An account with this phone number already exists. Sign in instead.';
    case 'ACCOUNT_BLOCKED':
      return 'This account has been blocked by IMAXX TV. Contact support for help.';
    case 'ACCOUNT_DELETION_PENDING':
      return 'This account is scheduled for deletion.';
    case 'RESET_TOKEN_INVALID':
      return 'This reset link has expired. Start again.';
    case 'CURRENT_PASSWORD_REQUIRED':
      return 'Enter your current password.';
    case 'INVALID_CURRENT_PASSWORD':
      return 'Your current password is incorrect.';
    case 'PIN_INVALID':
      final left = e.attemptsLeft;
      return left == null ? 'Incorrect PIN.' : 'Incorrect PIN. $left ${left == 1 ? 'try' : 'tries'} left.';
    case 'PIN_NOT_SET':
      return 'Set a parental PIN first.';
    case 'KIDS_RATING_TOO_HIGH':
      return 'Kids profiles can go up to U/A 13+.';
    case 'KIDS_PROFILE_LOCK':
      return 'Kids profiles can\'t be locked.';
    case 'PRIMARY_PROFILE':
      return 'The main profile can\'t be deleted or made a kids profile.';
    case 'PROFILE_LIMIT_REACHED':
      return 'You can have up to 5 profiles.';
    case 'TV_CODE_INVALID':
      return 'That code isn\'t valid. Check the code on your TV.';
    case 'TV_CODE_ALREADY_USED':
      return 'That code has already been used. Get a new one on your TV.';
    case 'PROFILE_REQUIRED':
      return 'Choose a profile first.';
    case 'EPISODE_REQUIRED':
      return 'Choose an episode to watch.';
    case 'VIDEO_NOT_AVAILABLE':
      return 'This video isn\'t ready yet. Try again later.';
    case 'DOWNLOADS_NOT_ALLOWED':
      return 'This title can\'t be downloaded.';
    case 'DOWNLOADS_REQUIRE_PLAN':
      return 'Your plan doesn\'t include downloads.';
    case 'DOWNLOAD_LIMIT_REACHED':
      return 'You\'ve reached your plan\'s download limit. Delete a download first.';
    case 'REVIEW_TEXT_NOT_ALLOWED':
      return 'Kids profiles can rate, but not write reviews.';
    case 'CANNOT_REPORT_OWN':
      return 'You can\'t report your own review.';
    case 'ALREADY_REPORTED':
      return 'You\'ve already reported this review.';
    case 'NOTHING_TO_REPORT':
      return 'This rating has no text to report.';
    case 'TOO_MANY_REPORTS':
      return 'You\'ve sent a lot of reports. Try again in an hour.';
    case 'TICKET_CLOSED':
      return 'This request is closed. Start a new one.';
    case 'VALIDATION_ERROR':
      final f = e.fieldErrors;
      return f.isEmpty ? 'Please check your details.' : f.values.first;
    default:
      if (e.status == 429 && e.retryAfter != null) return 'Too many attempts. Try again in ${_dur(e.retryAfter!)}.';
      return e.message;
  }
}

String _dur(int s) => s < 60 ? '$s seconds' : '${(s / 60).ceil()} minutes';

/// Six separate digit boxes backed by one hidden field; pastes and SMS autofill work.
class OtpInput extends StatefulWidget {
  const OtpInput({
    super.key,
    required this.onCompleted,
    this.length = 6,
    this.controller,
    this.error = false,
    this.obscure = false,
    this.boxWidth = 46,
  });
  final ValueChanged<String> onCompleted;
  final int length;
  final TextEditingController? controller;
  final bool error;

  /// Show dots instead of digits (PINs).
  final bool obscure;
  final double boxWidth;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  late final TextEditingController _c = widget.controller ?? TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _focus.addListener(() => setState(() {}));
  }

  void _changed() {
    setState(() {});
    if (_c.text.length == widget.length) widget.onCompleted(_c.text);
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    if (widget.controller == null) _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _c.text;
    return GestureDetector(
      onTap: () => _focus.requestFocus(),
      child: Stack(
        children: [
          Opacity(
            opacity: 0,
            child: SizedBox(
              height: 1,
              child: TextField(
                controller: _c,
                focusNode: _focus,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: widget.length,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                showCursor: false,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < widget.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: widget.boxWidth,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A2A2E),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      width: 1.4,
                      color: widget.error
                          ? const Color(0xFFE87C03)
                          : (_focus.hasFocus && i == text.length.clamp(0, widget.length - 1))
                          ? AppColors.gold
                          : Colors.transparent,
                    ),
                  ),
                  child: Text(i < text.length ? (widget.obscure ? '●' : text[i]) : '', style: AppText.h1),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Resend code in 0:42" → "Resend code".
class ResendTimer extends StatefulWidget {
  const ResendTimer({super.key, required this.seconds, required this.onResend});
  final int seconds;

  /// Sends a new code and returns the next cooldown in seconds.
  final Future<int> Function() onResend;

  @override
  State<ResendTimer> createState() => _ResendTimerState();
}

class _ResendTimerState extends State<ResendTimer> {
  late int _left = widget.seconds;
  Timer? _t;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _start(widget.seconds);
  }

  void _start(int s) {
    _t?.cancel();
    setState(() => _left = s);
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_left <= 1) t.cancel();
      setState(() => _left = (_left - 1).clamp(0, 9999));
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      _start(await widget.onResend());
      if (mounted) showToast(context, 'New code sent');
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.retryAfter != null) _start(e.retryAfter!);
      showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sending) return LinkText('Sending…', bold: false, color: AppColors.textMuted);
    if (_left > 0) {
      final m = _left ~/ 60, s = (_left % 60).toString().padLeft(2, '0');
      return LinkText('Resend code in $m:$s', bold: false, color: AppColors.textMuted);
    }
    return LinkText('Resend code', onTap: _resend, color: AppColors.gold);
  }
}

void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: AppText.bodyStrong),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
}

final emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
bool isEmail(String s) => emailRe.hasMatch(s.trim());

/// 10-digit Indian mobile, optionally with 0 / +91 prefix and spaces.
bool isPhone(String s) => RegExp(r'^(\+?91|0)?[6-9]\d{9}$').hasMatch(s.replaceAll(RegExp(r'[\s-]'), ''));

/// Returns an error, or null if the password meets the rules (8+ chars, a letter and a number).
String? passwordProblem(String p) {
  if (p.length < 8) return 'Use at least 8 characters.';
  if (!RegExp(r'[A-Za-z]').hasMatch(p)) return 'Add at least one letter.';
  if (!RegExp(r'\d').hasMatch(p)) return 'Add at least one number.';
  return null;
}
