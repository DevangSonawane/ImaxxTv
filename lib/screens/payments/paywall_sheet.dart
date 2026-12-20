import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/payments/billing.dart';
import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import 'checkout_screen.dart';
import 'plans_screen.dart';

/// `402 PAYMENT_REQUIRED` from a play call: offers what `details.options` allows.
/// True when the title can be played now.
Future<bool> showPaywall(BuildContext context, Media m, ApiException error) async {
  final options = PaywallOptions.fromDetails(error.details);
  final nav = Navigator.of(context);
  final open = await showModalBottomSheet<Future<PaymentOutcome?> Function()>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (sheet) {
      Future<PaymentOutcome?> checkout({required bool rent}) => nav.push(
        SmoothRoute<PaymentOutcome>(
          CheckoutScreen(
            item: TitlePurchase(titleId: m.id, title: m.title, rent: rent, windowHours: options.rentWindowHours),
          ),
        ),
      );
      final canPay = billing.canPay && !options.isEmpty;
      final changing = billing.subscription != null;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(canPay ? 'Watch ${m.title}' : m.title, style: AppText.h1),
              const SizedBox(height: 6),
              Text(
                canPay
                    ? 'Choose how to watch. It then plays on your phone, the website and every TV you\'re signed in on.'
                    : billing.canPay
                    ? error.message
                    : 'This title isn\'t included in your plan.',
                style: AppText.body,
              ),
              const SizedBox(height: 18),
              if (canPay) ...[
                if (options.subscription)
                  AuthButton(
                    label: changing ? 'Change plan' : 'See plans',
                    onTap: () => Navigator.pop(sheet, () => nav.push(SmoothRoute<PaymentOutcome>(const PlansScreen()))),
                  ),
                if (options.canRent) ...[
                  const SizedBox(height: 10),
                  AuthButton(
                    label: options.rentLabel,
                    primary: !options.subscription,
                    onTap: () => Navigator.pop(sheet, () => checkout(rent: true)),
                  ),
                ],
                if (options.canBuy) ...[
                  const SizedBox(height: 10),
                  AuthButton(
                    label: options.buyLabel,
                    primary: !options.subscription && !options.canRent,
                    onTap: () => Navigator.pop(sheet, () => checkout(rent: false)),
                  ),
                ],
              ],
              const SizedBox(height: 4),
              LinkText(canPay ? 'Not now' : 'OK', onTap: () => Navigator.pop(sheet), color: AppColors.textMuted),
            ],
          ),
        ),
      );
    },
  );
  return open != null && await open() == PaymentOutcome.done;
}
