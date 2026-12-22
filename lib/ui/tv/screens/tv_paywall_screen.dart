import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/payments/billing.dart';
import '../../../core/payments/unlock_watcher.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_page.dart';
import 'tv_pay_screen.dart';

/// `402 PAYMENT_REQUIRED` on a television: subscribe, rent or buy, each paid on the phone
/// ([TvPayScreen]). Pops with true once something was bought, and the title plays.
class TvPaywallScreen extends StatefulWidget {
  const TvPaywallScreen({super.key, required this.media, required this.error});
  final Media media;
  final ApiException error;

  static Route<bool> route(Media m, ApiException e) => PageRouteBuilder<bool>(
    pageBuilder: (_, _, _) => TvPaywallScreen(media: m, error: e),
  );

  @override
  State<TvPaywallScreen> createState() => _TvPaywallScreenState();
}

class _TvPaywallScreenState extends State<TvPaywallScreen> {
  late final UnlockWatcher _watcher = UnlockWatcher(billing);
  late final _options = PaywallOptions.fromDetails(widget.error.details);
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    _watcher.addListener(_unlocked);
  }

  /// Bought on another device. While the pay screen is open, it decides when to leave.
  void _unlocked() {
    if (mounted && !_paying) Navigator.of(context).pop(true);
  }

  Future<void> _pay(PayOrder order) async {
    _paying = true;
    final paid = await Navigator.of(context).push(TvPayScreen.route(order)) ?? false;
    _paying = false;
    if (mounted && (paid || _watcher.unlocked)) Navigator.of(context).pop(true);
  }

  /// A plan that doesn't cover this title is changed, not bought twice.
  void _subscribe() {
    final (:order, :note) = billing.orderFor();
    order == null ? tvNotice(context, note!) : _pay(order);
  }

  void _rent() => _pay(PayOrder.rent(widget.media.titleId));
  void _buy() => _pay(PayOrder.buy(widget.media.titleId));

  @override
  void dispose() {
    _watcher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final what = _options.sentence;
    final ways = [
      if (_options.subscription || _options.isEmpty) ('Subscribe', _subscribe),
      if (_options.canRent) (_options.rentLabel, _rent),
      if (_options.canBuy) (_options.buyLabel, _buy),
    ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX, vertical: TvSize.safeY),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Watch ${widget.media.title}', maxLines: 2, style: TvText.display.copyWith(fontSize: 56)),
            const SizedBox(height: 16),
            Text(
              what.isEmpty ? widget.error.message : '$what to watch ${widget.media.title}.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TvText.body.copyWith(fontSize: 28),
            ),
            const SizedBox(height: 16),
            Text('You pay on your phone, and it starts here by itself.', style: TvText.body.copyWith(fontSize: 28)),
            const SizedBox(height: 48),
            Row(
              children: [
                for (final (i, (label, pay)) in ways.indexed) ...[
                  TvButton(label: label, autofocus: i == 0, onSelect: pay),
                  const SizedBox(width: 20),
                ],
                TvButton(label: 'Not now', onSelect: () => Navigator.of(context).pop(false)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
