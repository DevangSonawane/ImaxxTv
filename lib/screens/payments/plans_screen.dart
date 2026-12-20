import 'package:flutter/material.dart';

import '../../core/payments/billing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import 'change_plan_screen.dart';
import 'checkout_screen.dart';
import 'payment_widgets.dart';

/// Every plan (`GET /plans`) with what this account can do with it: buy, extend or change.
/// Pops with the [PaymentOutcome] once something was bought.
class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  static Future<PaymentOutcome?> open(BuildContext context) =>
      Navigator.of(context).push(SmoothRoute<PaymentOutcome>(const PlansScreen()));

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  List<Plan>? _plans;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Entitlements must be known too: they decide Buy or Change.
  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await Future.wait<Object>([billing.api.plans(), billing.refresh()]);
      if (mounted) setState(() => _plans = r.first as List<Plan>);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _select(Plan p, PlanAction action) async {
    final outcome = await Navigator.of(context).push(
      SmoothRoute<PaymentOutcome>(
        action == PlanAction.change ? ChangePlanScreen(plan: p) : CheckoutScreen(item: PlanPurchase(p)),
      ),
    );
    if (outcome != null && mounted) Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final plans = _plans;
    return PaymentScaffold(
      title: 'Plans',
      child: plans == null
          ? LoadingOrError(error: _error, onRetry: _load)
          : ListenableBuilder(
              listenable: billing,
              builder: (context, _) => RefreshIndicator(
                color: AppColors.gold,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text(
                      'One account everywhere: your plan works on your phone, the website and every TV.',
                      style: AppText.body,
                    ),
                    const SizedBox(height: 16),
                    if (billing.upcoming != null)
                      PaymentCard(highlighted: true, child: Text(billing.upcoming!.line, style: AppText.bodyStrong)),
                    if (plans.isEmpty) Text('No plans are available right now.', style: AppText.body),
                    for (final p in plans) _card(p),
                    const SizedBox(height: 4),
                    Text('Prices include GST.', style: AppText.caption),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _card(Plan p) {
    final action = billing.actionFor(p);
    final (label, onTap) = switch (action) {
      PlanAction.buy => ('Buy', () => _select(p, action)),
      PlanAction.extend => (
        'Add another ${p.period == PlanPeriod.quarterly ? 'quarter' : p.period.unit}',
        () => _select(p, action),
      ),
      PlanAction.change => ('Change plan', () => _select(p, action)),
      PlanAction.scheduled => ('Change already scheduled', null),
      PlanAction.contactSupport => (
        'Contact support',
        () => showToast(context, 'Your plan was given by support. Contact support to change it.'),
      ),
      PlanAction.current => (null, null),
    };
    final mine = billing.subscription?.plan.id == p.id;
    return PaymentCard(
      highlighted: mine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(p.name, style: AppText.h2)),
              if (mine) const GoldBadge('YOUR PLAN'),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(p.priceLine, style: AppText.bodyStrong.copyWith(color: AppColors.gold)),
              if (p.originalPrice != null && p.originalPrice! > p.price) ...[
                const SizedBox(width: 8),
                Text(rupees(p.originalPrice!), style: AppText.body.copyWith(decoration: TextDecoration.lineThrough)),
              ],
            ],
          ),
          if (p.description != null && p.description!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(p.description!, style: AppText.body),
          ],
          const SizedBox(height: 10),
          for (final h in p.highlights)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  const Icon(Icons.check_rounded, size: 16, color: AppColors.gold),
                  const SizedBox(width: 8),
                  Expanded(child: Text(h, style: AppText.body)),
                ],
              ),
            ),
          if (label != null) ...[
            const SizedBox(height: 10),
            AuthButton(label: label, primary: action == PlanAction.buy || action == PlanAction.change, onTap: onTap),
          ],
        ],
      ),
    );
  }
}
