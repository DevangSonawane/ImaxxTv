import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/session.dart';
import '../../../core/payments/billing.dart';
import '../../../core/payments/payment_errors.dart';
import '../../../core/payments/qr_checkout.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_page.dart';
import '../widgets/tv_qr_code.dart';

/// "Pay on your phone": the code and QR code of `POST /checkout/qr`. Televisions never open
/// Razorpay. Pops with true once the phone has paid; Back cancels the code.
class TvPayScreen extends StatefulWidget {
  const TvPayScreen({super.key, required this.order});
  final PayOrder order;

  static Route<bool> route(PayOrder order) => tvRoute(TvPayScreen(order: order));

  @override
  State<TvPayScreen> createState() => _TvPayScreenState();
}

class _TvPayScreenState extends State<TvPayScreen> {
  late final QrCheckout _pay = QrCheckout(billing, widget.order);
  Timer? _leave;

  @override
  void initState() {
    super.initState();
    _pay.addListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    // Long enough to read "Payment received".
    if (_pay.done) _leave ??= Timer(const Duration(seconds: 2), _finish);
    setState(() {});
  }

  void _finish() {
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _leave?.cancel();
    _pay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _pay.code, page = code?.page, paid = _pay.status == PayCodeStatus.paid;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX, vertical: TvSize.safeY),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Pay on your phone', style: TvText.display.copyWith(fontSize: 56)),
                  const SizedBox(height: 16),
                  Text(
                    code?.item.line ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TvText.h2.copyWith(color: AppColors.gold),
                  ),
                  const SizedBox(height: 40),
                  if (_pay.error != null)
                    Text(_pay.error!, style: TvText.bodyStrong.copyWith(color: AppColors.live))
                  else if (code == null)
                    const SizedBox(
                      height: 160,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: CircularProgressIndicator(color: AppColors.gold),
                      ),
                    )
                  else ...[
                    Text(
                      page == null
                          ? 'In the IMAXX app on your phone, go to My Space → Pay for a TV and enter this code'
                          : 'Scan the QR code, or open $page and enter this code',
                      style: TvText.h2,
                    ),
                    const SizedBox(height: 24),
                    Text(code.code, style: TvText.display.copyWith(fontSize: 96, color: AppColors.gold)),
                    const SizedBox(height: 24),
                    Text(
                      payStatusLine(_pay.status),
                      style: TvText.h2.copyWith(color: paid ? AppColors.gold : AppColors.text),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(_account, style: TvText.body),
                  const SizedBox(height: 40),
                  if (!paid)
                    Row(
                      children: [
                        if (_pay.error != null) ...[
                          TvButton(label: 'Try again', autofocus: true, onSelect: _pay.start),
                          const SizedBox(width: 20),
                        ],
                        TvButton(
                          label: 'Cancel',
                          autofocus: _pay.error == null,
                          onSelect: () => Navigator.of(context).pop(false),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: 80),
            TvQrCode(url: paid ? null : code?.qrUrl, caption: 'Scan to pay', size: 440),
          ],
        ),
      ),
    );
  }

  /// Whoever's phone pays, it is for this account.
  String get _account {
    final u = session.user;
    final who = u?.email ?? u?.phone ?? u?.name;
    return who == null ? 'The payment is for the account this TV is signed in with.' : 'Paying for $who';
  }
}

String payStatusLine(PayCodeStatus s) => switch (s) {
  PayCodeStatus.pending || PayCodeStatus.expired => 'Scan with your phone to pay',
  PayCodeStatus.opened => 'Continue on your phone…',
  PayCodeStatus.paying => 'Waiting for payment…',
  PayCodeStatus.paid => 'Payment received ✔',
};

/// Every plan, or "choose on my phone". Picking one opens [TvPayScreen]. Pops with true once paid.
class TvPlansScreen extends StatefulWidget {
  const TvPlansScreen({super.key});

  static Route<bool> route() => tvRoute(const TvPlansScreen());

  @override
  State<TvPlansScreen> createState() => _TvPlansScreenState();
}

class _TvPlansScreenState extends State<TvPlansScreen> {
  List<Plan>? _plans;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Entitlements must be known too: they decide between buying and changing.
  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final r = await Future.wait<Object>([billing.api.plans(), billing.refresh()]);
      if (mounted) setState(() => _plans = r.first as List<Plan>);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = paymentError(e) ?? e.message);
    }
  }

  /// [p]: null to choose on the phone.
  Future<void> _select([Plan? p]) async {
    final (:order, :note) = billing.orderFor(p);
    if (order == null) return tvNotice(context, note!);
    final paid = await Navigator.of(context).push(TvPayScreen.route(order));
    if (paid == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final plans = _plans, changing = billing.subscription != null;
    return TvPage(
      title: changing ? 'Change plan' : 'Choose a plan',
      subtitle: 'You pay on your phone. One plan works on every device. Prices include GST.',
      children: [
        if (plans == null)
          TvLoading(error: _error, onRetry: _load)
        else ...[
          TvRow(
            title: 'Choose on my phone',
            note: 'Compare plans and enter a coupon there',
            autofocus: true,
            onSelect: _select,
          ),
          for (final p in plans)
            TvRow(
              title: p.name,
              note: p.highlights.join(' · '),
              value: billing.subscription?.plan.id == p.id ? 'Your plan · ${p.priceLine}' : p.priceLine,
              highlighted: billing.subscription?.plan.id == p.id,
              onSelect: () => _select(p),
            ),
        ],
      ],
    );
  }
}
