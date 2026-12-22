import 'package:flutter/material.dart';

import '../../core/payments/billing.dart';
import '../../core/payments/tv_payment.dart';
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart';
import 'payment_widgets.dart';

/// "Pay for a TV": opened by the QR code on a television (`https://<website>/pay?code=…`), or
/// with the code typed in. The payment belongs to the TV's account, so no sign-in is needed.
class TvPaymentScreen extends StatefulWidget {
  const TvPaymentScreen({super.key, this.code});
  final String? code;

  @override
  State<TvPaymentScreen> createState() => _TvPaymentScreenState();
}

class _TvPaymentScreenState extends State<TvPaymentScreen> {
  final TvPayment _pay = TvPayment(billing);
  late final _code = TextEditingController(text: widget.code);
  final _coupon = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (TvPayment.clean(widget.code) != null) _load();
  }

  @override
  void dispose() {
    _pay.dispose();
    _code.dispose();
    _coupon.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await _pay.load(_code.text);
    // A coupon entered on the television.
    if (mounted) _coupon.text = _pay.request?.couponCode ?? '';
  }

  void _start() {
    FocusScope.of(context).unfocus();
    _pay.pay(coupon: _coupon.text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _pay,
    builder: (context, _) {
      final r = _pay.request, finished = _pay.finished;
      return PopScope(
        canPop: !_pay.busy || r == null,
        child: PaymentScaffold(
          title: 'Pay for a TV',
          bottom: finished != null
              ? AuthButton(label: 'Close', onTap: () => Navigator.of(context).pop())
              : r == null
              ? AuthButton(label: 'Continue', loading: _pay.busy, onTap: _load)
              : AuthButton(label: _payLabel, loading: _pay.busy, onTap: _pay.canPay ? _start : null),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (_pay.error != null) ErrorBanner(_pay.error!),
              if (finished != null) ..._done(finished) else if (r == null) ..._entry() else ..._details(r),
            ],
          ),
        ),
      );
    },
  );

  /// The price can still change with a coupon, coins or credit: Razorpay shows the final one.
  String get _payLabel {
    final r = _pay.request!, plan = _pay.chosenPlan;
    if (_pay.isChange) return 'Change plan';
    if (_pay.forPlan) return plan == null ? 'Choose a plan' : 'Continue with ${plan.name}';
    return r.item.price == null ? 'Pay' : 'Pay ${rupees(r.item.price!)}';
  }

  List<Widget> _done(String message) => [
    const SizedBox(height: 60),
    Icon(
      _pay.unverified ? Icons.info_outline_rounded : Icons.check_circle_outline_rounded,
      size: 72,
      color: AppColors.gold,
    ),
    const SizedBox(height: 16),
    Text(message, style: AppText.h2, textAlign: TextAlign.center),
  ];

  List<Widget> _entry() => [
    const SizedBox(height: 20),
    const Icon(Icons.tv_rounded, size: 56, color: AppColors.gold),
    const SizedBox(height: 16),
    Text('Enter the code on your TV', style: AppText.h1, textAlign: TextAlign.center),
    const SizedBox(height: 24),
    AuthField(
      controller: _code,
      label: 'TV code (e.g. K7QM-3XPA)',
      autofocus: widget.code == null,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _load(),
    ),
  ];

  List<Widget> _details(PayRequest r) {
    final plan = _pay.chosenPlan, busy = _pay.busy;
    return [
      PaymentCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (r.account != null) Text('Paying for ${r.account}', style: AppText.caption),
            const SizedBox(height: 4),
            Text(r.choosePlan ? (_pay.isChange ? 'Change plan' : 'Choose a plan') : r.item.line, style: AppText.h2),
            if (r.currentPlan != null) ...[
              const SizedBox(height: 4),
              Text(
                plan == null ? 'Now on ${r.currentPlan!.name}' : '${r.currentPlan!.name} → ${plan.name}',
                style: AppText.body,
              ),
            ],
          ],
        ),
      ),
      if (r.choosePlan && _pay.plans.isEmpty) Text('No plans are available right now.', style: AppText.body),
      if (r.choosePlan)
        for (final p in _pay.plans)
          Semantics(
            button: true,
            selected: plan?.id == p.id,
            child: GestureDetector(
              onTap: busy ? null : () => _pay.choose(p),
              child: PaymentCard(
                highlighted: plan?.id == p.id,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: AppText.h2),
                    Text(p.priceLine, style: AppText.bodyStrong.copyWith(color: AppColors.gold)),
                    const SizedBox(height: 6),
                    Text(p.highlights.join(' · '), style: AppText.body),
                  ],
                ),
              ),
            ),
          ),
      if (_pay.forPlan)
        AutoRenewSwitch(
          value: _pay.autoRenew,
          period: plan?.period ?? PlanPeriod.monthly,
          onChanged: busy ? null : _pay.setAutoRenew,
        ),
      if (_pay.takesCoupon) AuthField(controller: _coupon, label: 'Coupon code (optional)'),
      if (!_pay.isChange)
        PaymentCard(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Use coins', style: AppText.bodyStrong),
            subtitle: Text('Pays part of it with the TV account\'s coins', style: AppText.caption),
            value: _pay.useCoins,
            activeThumbColor: AppColors.gold,
            onChanged: busy ? null : _pay.setUseCoins,
          ),
        ),
      if (_pay.isChange)
        Text(
          'An upgrade starts now, with credit for the unused part of the current plan. A cheaper plan starts when the paid period ends.',
          style: AppText.caption,
        ),
    ];
  }
}
