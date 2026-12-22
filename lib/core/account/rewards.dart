import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../auth/session.dart';

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
Map<String, dynamic> _obj(Object? v) => v is Map<String, dynamic> ? v : const {};

/// One line of the coin history; [amount] is negative when spent or expired.
class CoinEntry {
  const CoinEntry({required this.amount, required this.kind, this.note, this.expiresAt, this.createdAt});
  final int amount;
  final String kind;
  final String? note;
  final DateTime? expiresAt, createdAt;

  /// The note, else the kind in words ("referral_bonus" → "Referral bonus").
  String get label {
    if (note != null && note!.isNotEmpty) return note!;
    final words = kind.replaceAll('_', ' ').trim();
    return words.isEmpty ? 'Coins' : '${words[0].toUpperCase()}${words.substring(1)}';
  }

  factory CoinEntry.fromJson(Map<String, dynamic> j) => CoinEntry(
    amount: _int(j['amount']),
    kind: '${j['kind'] ?? ''}',
    note: j['note'] as String?,
    expiresAt: _date(j['expiresAt']),
    createdAt: _date(j['createdAt']),
  );
}

/// `GET /me/coins`.
class CoinWallet {
  const CoinWallet({
    this.balance = 0,
    this.rupeeValue = 0,
    this.expiringSoon = 0,
    this.items = const [],
    this.page = 1,
    this.hasMore = false,
  });
  final int balance;

  /// What the balance is worth at checkout.
  final num rupeeValue;

  /// Coins that expire within 30 days.
  final int expiringSoon;
  final List<CoinEntry> items;
  final int page;
  final bool hasMore;

  factory CoinWallet.fromJson(Map<String, dynamic> j) {
    final page = j['page'] == null ? 1 : _int(j['page']), limit = j['limit'] == null ? 20 : _int(j['limit']);
    return CoinWallet(
      balance: _int(j['balance']),
      rupeeValue: (j['rupeeValue'] as num?) ?? 0,
      expiringSoon: _int(j['expiringIn30Days']),
      items: [
        for (final i in (j['items'] is List ? j['items'] as List : const []).whereType<Map<String, dynamic>>())
          CoinEntry.fromJson(i),
      ],
      page: page,
      hasMore: page * limit < _int(j['total']),
    );
  }
}

/// `GET /me/referral`.
class Referral {
  const Referral({
    required this.code,
    required this.shareUrl,
    this.enabled = false,
    this.referrerCoins = 0,
    this.refereeCoins = 0,
    this.qualifyOn = '',
    this.invited = 0,
    this.verified = 0,
    this.rewarded = 0,
    this.coinsEarned = 0,
    this.referredBy,
  });
  final String code, shareUrl, qualifyOn;
  final bool enabled;
  final int referrerCoins, refereeCoins, invited, verified, rewarded, coinsEarned;

  /// Status of the referral this account joined with; null when it joined without one.
  final String? referredBy;

  /// When the coins arrive, from the rule's `qualifyOn` (sign-up or first payment).
  String get qualifyLine =>
      qualifyOn.contains('pay') || qualifyOn.contains('subscri') ? 'make their first payment' : 'join';

  factory Referral.fromJson(Map<String, dynamic> j) {
    final r = _obj(j['rules']), s = _obj(j['stats']);
    return Referral(
      code: '${j['code'] ?? ''}',
      shareUrl: '${j['shareUrl'] ?? ''}',
      enabled: j['enabled'] == true,
      referrerCoins: _int(r['referrerCoins']),
      refereeCoins: _int(r['refereeCoins']),
      qualifyOn: '${r['qualifyOn'] ?? ''}'.toLowerCase(),
      invited: _int(s['invited']),
      verified: _int(s['verified']),
      rewarded: _int(s['rewarded']),
      coinsEarned: _int(s['coinsEarned']),
      referredBy: j['referredBy'] is Map ? '${(j['referredBy'] as Map)['status'] ?? ''}' : null,
    );
  }
}

/// Coins and referrals.
class Rewards {
  Rewards([this._own]);
  final Session? _own;
  Session get _session => _own ?? session;
  ApiClient get _api => _session.api;

  /// Tells the open app that a friend's code from a link was added.
  final applied = ValueNotifier<int?>(null);

  Future<CoinWallet> coins({int page = 1}) async =>
      CoinWallet.fromJson(_obj(await _api.get('/me/coins?page=$page&limit=20')));

  Future<Referral> referral() async => Referral.fromJson(_obj(await _api.get('/me/referral')));

  /// Adds a friend's code; returns the coins it brings. `TOO_LATE`, `INVALID_CODE`,
  /// `OWN_CODE`, `ALREADY_REFERRED`, `REFERRALS_DISABLED`.
  Future<int> apply(String code) async {
    final d = _obj(await _api.post('/me/referral/apply', auth: true, body: {'code': code.trim().toUpperCase()}));
    return _int(d['refereeCoins']);
  }

  /// Adds the code remembered from a `/r/<code>` link as soon as someone signs in.
  void attach() {
    var last = _session.stage;
    _session.addListener(() {
      final now = _session.stage;
      final signedIn = last == SessionStage.signedOut && now == SessionStage.choosingProfile;
      if (now != last) last = now;
      if (signedIn) applyPending();
    });
  }

  Future<void> applyPending() async {
    try {
      final code = await _session.tokens.pendingReferral();
      if (code == null) return;
      try {
        applied.value = await apply(code);
      } on ApiException catch (e) {
        if (e.isTemporary) return; // tried again at the next sign-in
      }
      // Added, or refused for good (too late, already referred, own code).
      await _session.tokens.setPendingReferral(null);
    } catch (_) {}
  }
}

/// `details`-free wording for the referral errors, or null for other codes.
String? referralError(ApiException e) => switch (e.code) {
  'TOO_LATE' => 'A referral code can only be added within 7 days of joining.',
  'INVALID_CODE' => 'That referral code doesn\'t exist.',
  'OWN_CODE' => 'You can\'t use your own code.',
  'ALREADY_REFERRED' => 'You\'ve already added a referral code.',
  'REFERRALS_DISABLED' => 'Referrals are paused right now.',
  _ => null,
};

Rewards rewards = Rewards();
