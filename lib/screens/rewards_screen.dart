import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/account/rewards.dart';
import '../core/payments/models.dart' show rupees, shortDate;
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'auth/auth_widgets.dart';
import 'payments/payment_widgets.dart';

/// Refer & earn: my coins with their history, my referral code, and a friend's code.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key, this.friendCode});

  /// From a friend's `/r/<code>` link.
  final String? friendCode;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  late final _friend = TextEditingController(text: widget.friendCode);
  Referral? _referral;
  CoinWallet? _wallet;
  List<CoinEntry> _history = const [];
  Object? _error;
  String? _codeError;
  bool _applying = false, _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _friend.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final (r, w) = await (rewards.referral(), rewards.coins()).wait;
      if (!mounted) return;
      setState(() {
        _referral = r;
        _wallet = w;
        _history = w.items;
      });
    } on ParallelWaitError catch (e) {
      final (a, b) = e.errors as (AsyncError?, AsyncError?);
      if (mounted) setState(() => _error = (a ?? b)?.error);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _more() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final w = await rewards.coins(page: _wallet!.page + 1);
      if (mounted) {
        setState(() {
          _wallet = w;
          _history = [..._history, ...w.items];
        });
      }
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _share() {
    final r = _referral!;
    final box = context.findRenderObject() as RenderBox?;
    SharePlus.instance.share(
      ShareParams(
        text: 'Join me on IMAXX TV with my code ${r.code}: ${r.shareUrl}',
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _referral!.code));
    if (mounted) showToast(context, 'Code copied');
  }

  Future<void> _apply() async {
    if (_friend.text.trim().isEmpty) return setState(() => _codeError = 'Enter your friend\'s code.');
    FocusScope.of(context).unfocus();
    setState(() {
      _applying = true;
      _codeError = null;
    });
    try {
      final coins = await rewards.apply(_friend.text);
      if (!mounted) return;
      showToast(context, coins > 0 ? 'Code added. $coins coins are on their way.' : 'Code added');
      await _load();
    } catch (e) {
      if (mounted) setState(() => _codeError = friendlyError(e));
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _referral, w = _wallet;
    return PaymentScaffold(
      title: 'Refer & earn',
      child: r == null || w == null
          ? LoadingOrError(error: _error, onRetry: _load)
          : RefreshIndicator(
              color: AppColors.gold,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _coins(w),
                  if (r.enabled) _invite(r),
                  if (r.enabled && r.referredBy == null) _friendCode(r),
                  if (_history.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                      child: Text('Coin history', style: AppText.railTitle),
                    ),
                    for (final e in _history) _entry(e),
                    if (w.hasMore) TextButton(onPressed: _loadingMore ? null : _more, child: const Text('Show more')),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _coins(CoinWallet w) => PaymentCard(
    highlighted: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('My coins', style: AppText.caption),
        const SizedBox(height: 2),
        Text('${w.balance}', style: AppText.display),
        Text(
          w.balance == 0
              ? 'Coins take money off plans, rentals and purchases.'
              : 'Worth ${rupees(w.rupeeValue)} off your next payment',
          style: AppText.body,
        ),
        if (w.expiringSoon > 0) ...[
          const SizedBox(height: 6),
          Text('${w.expiringSoon} expire within 30 days', style: AppText.bodyStrong.copyWith(color: AppColors.gold)),
        ],
      ],
    ),
  );

  Widget _invite(Referral r) => PaymentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Invite friends', style: AppText.h2),
        const SizedBox(height: 4),
        Text(
          'You get ${r.referrerCoins} coins and they get ${r.refereeCoins} when they ${r.qualifyLine}.',
          style: AppText.body,
        ),
        const SizedBox(height: 14),
        Pressable(
          onTap: _copy,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.strokeStrong),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(r.code, style: AppText.h1.copyWith(letterSpacing: 3, color: AppColors.gold)),
                const SizedBox(width: 10),
                const Icon(Icons.copy_rounded, size: 18, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        AuthButton(label: 'Share my link', onTap: _share),
        const SizedBox(height: 14),
        Row(
          children: [
            _stat('${r.invited}', 'Joined'),
            _stat('${r.verified}', 'Qualified'),
            _stat('${r.coinsEarned}', 'Coins earned'),
          ],
        ),
      ],
    ),
  );

  Widget _stat(String value, String label) => Expanded(
    child: Column(
      children: [
        Text(value, style: AppText.h2),
        Text(label, style: AppText.caption, textAlign: TextAlign.center),
      ],
    ),
  );

  Widget _friendCode(Referral r) => PaymentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Have a friend\'s code?', style: AppText.h2),
        const SizedBox(height: 4),
        Text('Add it within 7 days of joining.', style: AppText.body),
        const SizedBox(height: 12),
        AuthField(
          controller: _friend,
          label: 'Referral code',
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _apply(),
          errorText: _codeError,
          inputFormatters: [LengthLimitingTextInputFormatter(12)],
        ),
        AuthButton(label: 'Add code', primary: false, loading: _applying, onTap: _apply),
      ],
    ),
  );

  Widget _entry(CoinEntry e) => ListTile(
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    title: Text(e.label, style: AppText.bodyStrong),
    subtitle: Text(
      [
        if (e.createdAt != null) shortDate(e.createdAt!, alwaysYear: true),
        if (e.amount > 0 && e.expiresAt != null) 'use by ${shortDate(e.expiresAt!, alwaysYear: true)}',
      ].join(' · '),
      style: AppText.caption,
    ),
    trailing: Text(
      '${e.amount > 0 ? '+' : ''}${e.amount}',
      style: AppText.bodyStrong.copyWith(color: e.amount > 0 ? AppColors.gold : AppColors.textMuted),
    ),
  );
}
