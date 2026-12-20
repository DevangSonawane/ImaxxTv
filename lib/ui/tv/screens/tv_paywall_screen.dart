import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/session.dart';
import '../../../core/payments/billing.dart';
import '../../../core/payments/unlock_watcher.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_qr_code.dart';

/// `402 PAYMENT_REQUIRED` on a television: no payment here. The user buys on the phone or
/// the website, this screen notices and pops with true, and the title plays.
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
  late final UnlockWatcher _watcher = UnlockWatcher(billing, session);
  late final _options = PaywallOptions.fromDetails(widget.error.details);
  String? _note;

  @override
  void initState() {
    super.initState();
    _watcher.addListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    if (_watcher.unlocked) return Navigator.of(context).pop(true);
    setState(() {});
  }

  Future<void> _checkNow() async {
    await _watcher.check();
    if (mounted && !_watcher.unlocked) setState(() => _note = 'Nothing new yet. It can take a minute after paying.');
  }

  @override
  void dispose() {
    _watcher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = _watcher.code?.qrUrl;
    final what = _options.sentence;
    final subscribe = _options.subscription || _options.isEmpty;
    final verb = subscribe ? 'subscribe' : 'watch';
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(TvSize.safeX, TvSize.safeY, TvSize.safeX, TvSize.safeY),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    url == null ? 'Use your phone to $verb' : 'Scan to $verb',
                    style: TvText.display.copyWith(fontSize: 56),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    what.isEmpty ? widget.error.message : '$what to watch ${widget.media.title}.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TvText.body.copyWith(fontSize: 28),
                  ),
                  const SizedBox(height: 40),
                  Text(
                    url == null
                        ? '1.  Open the IMAXX app on your phone'
                        : '1.  Scan the code, or open the IMAXX app on your phone',
                    style: TvText.h2,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    subscribe
                        ? '2.  Go to My Space → Subscription and choose a plan'
                        : '2.  Find ${widget.media.title} and press Play',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TvText.h2,
                  ),
                  const SizedBox(height: 16),
                  Text('3.  It starts here by itself', style: TvText.h2),
                  const SizedBox(height: 16),
                  Text(_signedInAs, style: TvText.body),
                  const SizedBox(height: 40),
                  Row(
                    children: [
                      TvButton(label: 'I\'ve paid, check now', autofocus: true, onSelect: _checkNow),
                      const SizedBox(width: 20),
                      TvButton(label: 'Not now', onSelect: () => Navigator.of(context).pop(false)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(_note ?? '', style: TvText.body),
                ],
              ),
            ),
            TvQrCode(url: url, caption: 'Scan to $verb'),
          ],
        ),
      ),
    );
  }

  /// Plans belong to an account: the phone must use the same one.
  String get _signedInAs {
    final u = session.user;
    final who = u?.email ?? u?.phone ?? u?.name;
    return who == null ? 'Use the account this TV is signed in with.' : 'Use the same account: $who';
  }
}
