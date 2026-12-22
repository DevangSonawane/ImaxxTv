import 'package:flutter/material.dart';

import '../../core/account/rewards.dart';
import '../../core/api/api_client.dart';
import '../../core/payments/billing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import 'change_plan_screen.dart';
import 'payment_widgets.dart';

/// What is being bought.
sealed class PurchaseItem {
  const PurchaseItem();
  String get name;
  String get doneMessage;
}

class PlanPurchase extends PurchaseItem {
  const PlanPurchase(this.plan);
  final Plan plan;

  @override
  String get name => '${plan.name} (${plan.period.label.toLowerCase()})';
  @override
  String get doneMessage => 'You\'re on ${plan.name}. Enjoy!';
}

class TitlePurchase extends PurchaseItem {
  const TitlePurchase({required this.titleId, required this.title, required this.rent, this.windowHours});
  final String titleId, title;
  final bool rent;
  final int? windowHours;

  @override
  String get name => title;
  @override
  String get doneMessage => rent ? 'Rented: $title' : 'You own $title';
}

/// Review, then pay. A plan first lets the user pick auto-renewal and a coupon; the price
/// to confirm always comes from the checkout call. Pops with the [PaymentOutcome].
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.item});
  final PurchaseItem item;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _code = TextEditingController();
  late bool _autoRenew = billing.subscription == null;
  CouponPreview? _coupon;
  String? _couponError, _error;
  Checkout? _checkout;
  bool _busy = false, _checkingCoupon = false, _useCoins = false;

  /// Null until known; the switch only shows when there is something to use.
  CoinWallet? _wallet;

  Plan? get _plan => switch (widget.item) {
    PlanPurchase(:final plan) => plan,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    _loadCoins();
    if (_plan == null) _prepare(); // the price of a title needs no choices first
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadCoins() async {
    try {
      final w = await rewards.coins();
      if (mounted) setState(() => _wallet = w);
    } on ApiException catch (_) {
      // Paying works without them.
    }
  }

  void _setCoins(bool on) {
    setState(() => _useCoins = on);
    if (_checkout != null) _prepare(); // a new price
  }

  Future<void> _applyCoupon() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty || _checkingCoupon) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _checkingCoupon = true;
      _coupon = null;
      _couponError = null;
    });
    try {
      final c = await billing.api.validateCoupon(code, _plan!.id);
      if (mounted) setState(() => _coupon = c);
    } catch (e) {
      if (mounted) setState(() => _couponError = friendlyError(e));
    } finally {
      if (mounted) setState(() => _checkingCoupon = false);
    }
  }

  void _removeCoupon() => setState(() {
    _coupon = null;
    _couponError = null;
    _code.clear();
  });

  /// Asks for the price. Free trials without auto-renewal and 100% coupons are granted here.
  Future<void> _prepare() async {
    // A code typed but not applied: check it first, so nobody pays full price by mistake.
    if (_plan != null && _coupon == null && _code.text.trim().isNotEmpty) {
      await _applyCoupon();
      if (!mounted || _coupon == null) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final c = await switch (widget.item) {
        PlanPurchase(:final plan) => billing.api.buyPlan(
          plan.id,
          couponCode: _coupon?.code,
          autoRenew: _autoRenew,
          useCoins: _useCoins,
        ),
        TitlePurchase(:final titleId, rent: true) => billing.api.rent(titleId, useCoins: _useCoins),
        TitlePurchase(:final titleId) => billing.api.buy(titleId, useCoins: _useCoins),
      };
      if (c.isGranted) return await _finish(c);
      if (mounted) setState(() => _checkout = c);
    } on ApiException catch (e) {
      if (!mounted) return;
      final plan = _plan;
      switch (e.code) {
        case 'SUBSCRIPTION_ACTIVE' when plan != null:
          // Bought elsewhere meanwhile: the same plan through a plan change.
          await billing.tryRefresh();
          if (!mounted) return;
          final nav = Navigator.of(context);
          final outcome = await nav.push(SmoothRoute<PaymentOutcome>(ChangePlanScreen(plan: plan)));
          if (mounted) nav.pop(outcome);
        case 'ALREADY_RENTED' || 'ALREADY_OWNED':
          showToast(context, friendlyError(e));
          await billing.tryRefresh();
          if (mounted) Navigator.of(context).pop(PaymentOutcome.done);
        default:
          setState(() => _error = friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _finish(_checkout!);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish(Checkout c) async {
    final outcome = await billing.complete(c);
    if (!mounted) return;
    showPaymentDone(context, outcome, widget.item.doneMessage);
    Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final c = _checkout, plan = _plan;
    return PopScope(
      canPop: !_busy,
      child: PaymentScaffold(
        title: c == null && plan != null ? 'Your plan' : 'Confirm and pay',
        bottom: c != null
            ? AuthButton(
                label: c.total > 0 ? 'Pay ${rupees(c.total)}' : 'Approve auto-pay',
                loading: _busy,
                onTap: _pay,
              )
            : AuthButton(
                label: _error != null && plan == null ? 'Try again' : 'Continue',
                loading: _busy,
                onTap: _prepare,
              ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (_error != null) ErrorBanner(_error!),
            PaymentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.item.name, style: AppText.h2),
                  const SizedBox(height: 4),
                  Text(switch (widget.item) {
                    PlanPurchase(:final plan) => plan.priceLine,
                    TitlePurchase(rent: true, :final windowHours) =>
                      windowHours == null ? 'Rental' : 'Rental · watch within $windowHours hours',
                    TitlePurchase() => 'Yours to keep, no expiry',
                  }, style: AppText.body),
                ],
              ),
            ),
            if (c != null) ..._confirm(c) else if (plan != null) ..._choices(plan),
            if ((_wallet?.balance ?? 0) > 0 && (c == null || plan == null)) _coinSwitch(_wallet!),
          ],
        ),
      ),
    );
  }

  Widget _coinSwitch(CoinWallet w) => PaymentCard(
    highlighted: _useCoins,
    child: SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('Use my coins', style: AppText.bodyStrong),
      subtitle: Text('${w.balance} coins, worth ${rupees(w.rupeeValue)}', style: AppText.caption),
      value: _useCoins,
      activeThumbColor: AppColors.gold,
      onChanged: _busy ? null : _setCoins,
    ),
  );

  List<Widget> _choices(Plan plan) => [
    AutoRenewSwitch(
      value: _autoRenew,
      period: plan.period,
      onChanged: _busy ? null : (v) => setState(() => _autoRenew = v),
    ),
    if (_coupon != null)
      PaymentCard(
        highlighted: true,
        child: Row(
          children: [
            const Icon(Icons.local_offer_outlined, size: 20, color: AppColors.gold),
            const SizedBox(width: 10),
            Expanded(child: Text(_coupon!.line, style: AppText.bodyStrong)),
            LinkText('Remove', onTap: _busy ? null : _removeCoupon, color: AppColors.textMuted),
          ],
        ),
      )
    else
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AuthField(
              controller: _code,
              label: 'Coupon code (optional)',
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _applyCoupon(),
              errorText: _couponError,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            child: AuthButton(label: 'Apply', primary: false, loading: _checkingCoupon, onTap: _applyCoupon),
          ),
        ],
      ),
  ];

  List<Widget> _confirm(Checkout c) {
    final b = c.breakdown;
    return [
      PaymentCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (b != null) ...[
              AmountRow('Price', rupees(b.listPrice)),
              if (b.discount > 0) AmountRow('Discount', '-${rupees(b.discount)}'),
              if (c.coinDiscount > 0) AmountRow('${c.coinsUsed} coins', '-${rupees(c.coinDiscount)}'),
              if (b.tax > 0) AmountRow('${b.pricesIncludeGst ? 'Includes GST' : 'GST'} (${b.gstRate}%)', rupees(b.tax)),
              const Divider(color: AppColors.stroke),
            ],
            AmountRow('Total today', rupees(c.total), strong: true),
            const SizedBox(height: 8),
            Text(c.summary(_plan?.period), style: AppText.body),
          ],
        ),
      ),
      if (c.autoRenew)
        Text(
          c.total > 0 ? 'You\'ll approve auto-pay with this payment. Cancel any time in My Space → Subscription.' : 'You\'ll approve auto-pay now. Your bank may make a ₹1–₹5 check, which is refunded. Cancel any time in My Space → Subscription.',
          style: AppText.caption,
        ),
      if (_plan != null)
        Align(
          alignment: Alignment.centerLeft,
          child: LinkText(
            'Change auto-renewal, coupon or coins',
            onTap: _busy ? null : () => setState(() => _checkout = null),
            color: AppColors.gold,
          ),
        ),
    ];
  }
}
