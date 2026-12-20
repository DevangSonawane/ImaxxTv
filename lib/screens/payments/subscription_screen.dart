import 'package:flutter/material.dart';

import '../../core/catalogue/catalogue_repository.dart';
import '../../core/payments/billing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/poster_art.dart';
import '../auth/auth_widgets.dart';
import '../details_screen.dart';
import 'billing_screen.dart';
import 'payment_widgets.dart';
import 'plans_screen.dart';

/// My plan and my titles (`/me/entitlements`), auto-renewal (`/me/autopay`) and payments.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  Autopay? _autopay;
  Object? _error;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      await billing.refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    await _loadAutopay();
  }

  Future<void> _loadAutopay() async {
    try {
      final a = await billing.api.autopay();
      if (mounted) setState(() => _autopay = a);
    } catch (_) {
      // The plan card still shows the dates from the entitlements.
    }
  }

  Future<void> _openPlans() async {
    if (await PlansScreen.open(context) != null && mounted) await _loadAutopay();
  }

  Future<void> _cancel() async {
    final until = _autopay?.accessUntil ?? billing.subscription?.endsAt;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Cancel auto-renewal?', style: AppText.h2),
        content: Text(
          'You won\'t be charged again.${until == null ? '' : ' You can keep watching until ${shortDate(until, alwaysYear: true)}.'}',
          style: AppText.body,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel auto-renewal', style: TextStyle(color: AppColors.live)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await billing.cancelAutopay();
      await _loadAutopay();
      if (mounted) showToast(context, 'Auto-renewal cancelled');
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) => PaymentScaffold(
    title: 'Subscription',
    child: ListenableBuilder(
      listenable: billing,
      builder: (context, _) {
        final e = billing.entitlements;
        if (e == null) return LoadingOrError(error: _error, onRetry: _load);
        return RefreshIndicator(
          color: AppColors.gold,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (_error != null) ErrorBanner(friendlyError(_error!)),
              e.subscription == null ? _noPlan() : _plan(e.subscription!, e.upcoming),
              if (e.rentals.isNotEmpty) ..._titles('Rented', e.rentals),
              if (e.purchases.isNotEmpty) ..._titles('Bought', e.purchases),
              const SizedBox(height: 8),
              PaymentCard(
                child: Pressable(
                  onTap: () => openPaymentPage(context, const BillingScreen()),
                  child: Row(
                    children: [
                      const Icon(Icons.receipt_long_outlined, color: AppColors.textMuted),
                      const SizedBox(width: 12),
                      Expanded(child: Text('Payment history and invoices', style: AppText.bodyStrong)),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _noPlan() => PaymentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('No active plan', style: AppText.h2),
        if (billing.canPay) ...[
          const SizedBox(height: 4),
          Text('Subscribe to watch everything included with IMAXX TV.', style: AppText.body),
          const SizedBox(height: 14),
          AuthButton(label: 'See plans', onTap: _openPlans),
        ],
      ],
    ),
  );

  Widget _plan(Subscription s, UpcomingPlan? next) {
    final a = _autopay;
    // `autoRenew` is off once cancelled, or while a downgrade waits.
    final renewsOn = a?.nextChargeAt ?? s.endsAt;
    final until = a?.accessUntil ?? s.endsAt;
    final amount = a?.renewalAmount;
    return PaymentCard(
      highlighted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(s.plan.name, style: AppText.h1)),
              if (s.source == 'trial') const GoldBadge('FREE TRIAL'),
            ],
          ),
          const SizedBox(height: 2),
          Text(s.plan.priceLine, style: AppText.body),
          const SizedBox(height: 10),
          if (s.autoRenew && renewsOn != null)
            Text(
              'Renews on ${shortDate(renewsOn, alwaysYear: true)}${amount == null ? '' : ' for ${rupees(amount)}'}',
              style: AppText.bodyStrong,
            )
          else if (until != null)
            Text('Watch until ${shortDate(until, alwaysYear: true)}', style: AppText.bodyStrong),
          if (next != null) ...[
            const SizedBox(height: 4),
            Text(next.line, style: AppText.bodyStrong.copyWith(color: AppColors.gold)),
          ],
          if (!s.isSelfServe) ...[
            const SizedBox(height: 8),
            Text('This plan was given by support. Contact support to change it.', style: AppText.caption),
          ] else ...[
            if (billing.canPay) ...[
              const SizedBox(height: 14),
              AuthButton(label: next == null ? 'Change plan' : 'See plans', onTap: _openPlans),
            ],
            // After a downgrade the new plan's auto-renewal can be cancelled too.
            if (s.autoRenew || (a?.renews ?? false)) ...[
              const SizedBox(height: 10),
              AuthButton(label: 'Cancel auto-renewal', primary: false, loading: _cancelling, onTap: _cancel),
            ],
          ],
        ],
      ),
    );
  }

  List<Widget> _titles(String heading, List<OwnedTitle> titles) => [
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Text(heading, style: AppText.railTitle),
    ),
    for (final t in titles) _title(t),
  ];

  Widget _title(OwnedTitle t) {
    final m = mediaFromCard(t.card);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        scale: 0.98,
        onTap: () => Navigator.of(context).push(SmoothRoute<void>(DetailsScreen(media: m))),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(width: 112, height: 63, child: PosterArt(media: m, landscape: true, showTitle: false)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.title, style: AppText.bodyStrong),
                  Text(
                    t.expiresAt != null
                        ? 'Expires ${_expiry(t.expiresAt!)}'
                        : t.since != null
                        ? 'Bought ${shortDate(t.since!, alwaysYear: true)}'
                        : 'Yours to keep',
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _expiry(DateTime at) {
    final left = at.difference(DateTime.now());
    if (left.inMinutes < 60) return 'in ${left.inMinutes.clamp(1, 59)} min';
    if (left.inHours < 48) return 'in ${left.inHours} h';
    return 'on ${shortDate(at)}';
  }
}
