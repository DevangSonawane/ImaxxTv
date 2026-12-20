import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/payments/billing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import 'checkout_screen.dart';
import 'payment_widgets.dart';

/// Upgrade or downgrade to [plan]: the server's preview first, then the change.
/// Upgrades start now; downgrades when the paid period ends. Pops with the [PaymentOutcome].
class ChangePlanScreen extends StatefulWidget {
  const ChangePlanScreen({super.key, required this.plan});
  final Plan plan;

  @override
  State<ChangePlanScreen> createState() => _ChangePlanScreenState();
}

class _ChangePlanScreenState extends State<ChangePlanScreen> {
  /// Keeps the choice the current plan was bought with.
  late bool _autoRenew = billing.subscription?.autoRenew ?? true;
  PlanChange? _preview;
  String? _error;
  bool _busy = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _preview = null;
      _error = null;
    });
    try {
      final p = await billing.api.previewChange(widget.plan.id, autoRenew: _autoRenew);
      if (mounted && seq == _seq) setState(() => _preview = p);
    } on ApiException catch (e) {
      if (!mounted || seq != _seq) return;
      if (e.code == 'NO_SUBSCRIPTION') {
        // The plan ended meanwhile: a normal purchase.
        await billing.tryRefresh();
        if (!mounted) return;
        final nav = Navigator.of(context);
        final outcome = await nav.push(SmoothRoute<PaymentOutcome>(CheckoutScreen(item: PlanPurchase(widget.plan))));
        if (mounted) nav.pop(outcome);
        return;
      }
      setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _confirm() async {
    final preview = _preview!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final checkout = await billing.api.changePlan(widget.plan.id, autoRenew: _autoRenew);
      final outcome = await billing.complete(checkout);
      if (!mounted) return;
      final change = checkout.change ?? preview;
      showPaymentDone(
        context,
        outcome,
        change.isUpgrade
            ? 'You\'re on ${widget.plan.name} now. Enjoy!'
            : billing.upcoming?.line ??
                  '${widget.plan.name} starts ${change.effectiveAt == null ? 'next' : 'on ${shortDate(change.effectiveAt!)}'}',
      );
      Navigator.of(context).pop(outcome);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview, current = billing.subscription?.plan;
    return PopScope(
      canPop: !_busy,
      child: PaymentScaffold(
        title: p == null ? 'Change plan' : (p.isUpgrade ? 'Upgrade plan' : 'Downgrade plan'),
        bottom: p == null
            ? null
            : AuthButton(
                label: p.chargeNow > 0
                    ? 'Pay ${rupees(p.chargeNow)}'
                    : _autoRenew && p.nextChargeAt != null
                    ? 'Approve auto-pay'
                    : 'Confirm change',
                loading: _busy,
                onTap: _confirm,
              ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (_error != null)
              ErrorBanner(
                _error!,
                action: p == null ? LinkText('Try again', onTap: _load, color: AppColors.gold) : null,
              ),
            PaymentCard(
              child: Row(
                children: [
                  if (current != null) ...[
                    Expanded(child: _plan('Now', current)),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Icon(Icons.arrow_forward_rounded, color: AppColors.textMuted),
                    ),
                  ],
                  Expanded(child: _plan('New', widget.plan)),
                ],
              ),
            ),
            AutoRenewSwitch(
              value: _autoRenew,
              period: widget.plan.period,
              onChanged: _busy
                  ? null
                  : (v) {
                      _autoRenew = v;
                      _load();
                    },
            ),
            if (p != null)
              PaymentCard(
                highlighted: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (p.credit > 0) AmountRow('Credit for your current plan', rupees(p.credit)),
                    AmountRow('To pay now', rupees(p.chargeNow), strong: true),
                    if (p.effectiveAt != null)
                      AmountRow('Starts', p.isUpgrade ? 'Now' : shortDate(p.effectiveAt!, alwaysYear: true)),
                    if (p.newPlanUntil != null) AmountRow('Runs until', shortDate(p.newPlanUntil!, alwaysYear: true)),
                    const SizedBox(height: 8),
                    Text(p.message, style: AppText.body),
                  ],
                ),
              )
            else if (_error == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator(color: AppColors.gold)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _plan(String label, Plan p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppText.caption),
      const SizedBox(height: 2),
      Text(p.name, style: AppText.h2),
      Text(p.priceLine, style: AppText.body),
    ],
  );
}
