import 'package:flutter/material.dart';

import '../../core/payments/billing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';

/// Black page with a title bar, shared by the plan, checkout and billing screens.
class PaymentScaffold extends StatelessWidget {
  const PaymentScaffold({super.key, required this.title, required this.child, this.bottom});
  final String title;
  final Widget child;

  /// Pinned under the content: the pay button.
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      title: Text(title, style: AppText.h2),
    ),
    body: child,
    bottomNavigationBar: bottom == null
        ? null
        : SafeArea(
            child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: bottom),
          ),
  );
}

class PaymentCard extends StatelessWidget {
  const PaymentCard({super.key, required this.child, this.highlighted = false});
  final Widget child;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: highlighted ? AppColors.gold : AppColors.stroke),
    ),
    // Switches and list tiles draw their ink on a Material.
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// "Discount          -₹20"
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.value, {super.key, this.strong = false});
  final String label, value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = strong ? AppText.h2 : AppText.body;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: strong ? style : AppText.bodyStrong),
        ],
      ),
    );
  }
}

/// Auto-renewal on / off, with what it means.
class AutoRenewSwitch extends StatelessWidget {
  const AutoRenewSwitch({super.key, required this.value, required this.period, this.onChanged});
  final bool value;
  final PlanPeriod period;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => PaymentCard(
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Renew automatically', style: AppText.bodyStrong),
              const SizedBox(height: 4),
              Text(
                value
                    ? 'Charged every ${period.unit} by UPI AutoPay or card. Cancel any time.'
                    : 'One payment for one ${period.unit == '3 months' ? 'quarter' : period.unit}. Nothing is charged after that.',
                style: AppText.caption,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Switch(value: value, onChanged: onChanged, activeThumbColor: AppColors.gold),
      ],
    ),
  );
}

/// Loading, error + retry, or the content.
class LoadingOrError extends StatelessWidget {
  const LoadingOrError({super.key, this.error, required this.onRetry});
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: error == null
        ? const CircularProgressIndicator(color: AppColors.gold)
        : Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(friendlyError(error!), style: AppText.body, textAlign: TextAlign.center),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
  );
}

/// The toast after a payment.
void showPaymentDone(BuildContext context, PaymentOutcome outcome, String message) => showToast(
  context,
  outcome == PaymentOutcome.done ? message : 'Payment received. Your access will appear in a minute or two.',
);

void openPaymentPage(BuildContext context, Widget page) => Navigator.of(context).push(SmoothRoute<void>(page));
