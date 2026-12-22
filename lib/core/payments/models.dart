/// Data shapes returned by the IMAXX Payments API (PAYMENTS_API_v2.md).
/// Amounts are rupees with GST included; only Razorpay's own options are in paise.
library;

import '../catalogue/models.dart';

List<Map<String, dynamic>> _maps(Object? v) => [...(v is List ? v : const []).whereType<Map<String, dynamic>>()];
Map<String, dynamic>? _map(Object? v) => v is Map<String, dynamic> ? v : null;
int? _int(Object? v) => (v as num?)?.toInt();
DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

// ---------------------------------------------------------------- formatting

/// "₹99", "₹1,499", "₹15.10" (Indian digit grouping).
String rupees(num amount) {
  final whole = amount == amount.roundToDouble();
  final parts = (whole ? amount.round().toString() : amount.toStringAsFixed(2)).split('.');
  var digits = parts.first.replaceFirst('-', '');
  if (digits.length > 3) {
    final tail = digits.substring(digits.length - 3);
    final head = digits.substring(0, digits.length - 3);
    digits = '${head.replaceAllMapped(RegExp(r'\B(?=(\d{2})+$)'), (_) => ',')},$tail';
  }
  return '${amount < 0 ? '-' : ''}₹$digits${parts.length > 1 ? '.${parts[1]}' : ''}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "20 Jan 2027", or "20 Jan" in the current year.
String shortDate(DateTime d, {bool alwaysYear = false}) {
  final l = d.toLocal();
  final year = alwaysYear || l.year != DateTime.now().year ? ' ${l.year}' : '';
  return '${l.day} ${_months[l.month - 1]}$year';
}

// ---------------------------------------------------------------- plans

enum PlanPeriod {
  monthly('month', 'Monthly'),
  quarterly('3 months', 'Quarterly'),
  yearly('year', 'Yearly');

  const PlanPeriod(this.unit, this.label);

  /// "₹99 / [unit]", "every [unit]".
  final String unit, label;

  static PlanPeriod parse(Object? v) => values.firstWhere((p) => p.name == v, orElse: () => monthly);
}

class Plan {
  const Plan({
    required this.id,
    required this.name,
    this.description,
    this.features = const [],
    this.period = PlanPeriod.monthly,
    this.price = 0,
    this.originalPrice,
    this.maxScreens,
    this.maxQuality,
    this.downloadsAllowed = false,
    this.maxDownloads,
    this.hasAds = false,
  });

  final String id, name;
  final String? description, maxQuality;
  final List<String> features;
  final PlanPeriod period;
  final num price;

  /// Struck-through price, when the plan is discounted.
  final num? originalPrice;
  final int? maxScreens, maxDownloads;
  final bool downloadsAllowed, hasAds;

  String get priceLine => '${rupees(price)} / ${period.unit}';

  /// What the plan card lists: its limits, then the admin's own feature lines.
  List<String> get highlights => [
    if (maxQuality != null) 'Up to $maxQuality video',
    if (maxScreens != null) 'Watch on $maxScreens ${maxScreens == 1 ? 'screen' : 'screens'} at a time',
    if (downloadsAllowed) maxDownloads == null ? 'Downloads' : 'Up to $maxDownloads downloads' else 'No downloads',
    hasAds ? 'With ads' : 'No ads',
    ...features,
  ];

  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
    id: '${j['id']}',
    name: (j['name'] as String?) ?? '',
    description: j['description'] as String?,
    features: [...(j['features'] is List ? j['features'] as List : const []).whereType<String>()],
    period: PlanPeriod.parse(j['period']),
    price: (j['price'] as num?) ?? 0,
    originalPrice: j['originalPrice'] as num?,
    maxScreens: _int(j['maxScreens']),
    maxQuality: j['maxQuality']?.toString(),
    downloadsAllowed: j['downloadsAllowed'] == true,
    maxDownloads: _int(j['maxDownloads']),
    hasAds: j['hasAds'] == true,
  );
}

// ---------------------------------------------------------------- entitlements

class Subscription {
  const Subscription({required this.plan, this.startsAt, this.endsAt, this.source, this.autoRenew = false});
  final Plan plan;
  final DateTime? startsAt, endsAt;

  /// `razorpay` or `trial`: bought here. `admin`: given by support.
  final String? source;
  final bool autoRenew;

  /// Change / cancel buttons are only for plans bought here.
  bool get isSelfServe => source == 'razorpay' || source == 'trial';

  factory Subscription.fromJson(Map<String, dynamic> j) => Subscription(
    plan: Plan.fromJson(_map(j['plan']) ?? const {}),
    startsAt: _date(j['startsAt']),
    endsAt: _date(j['endsAt']),
    source: j['source'] as String?,
    autoRenew: j['autoRenew'] == true,
  );
}

/// The plan that takes over when the current one ends (after a downgrade).
class UpcomingPlan {
  const UpcomingPlan({required this.plan, this.startsAt, this.autoRenew = false});
  final Plan plan;
  final DateTime? startsAt;
  final bool autoRenew;

  /// "Basic starts on 20 Jan".
  String get line => startsAt == null ? '${plan.name} starts next' : '${plan.name} starts on ${shortDate(startsAt!)}';

  factory UpcomingPlan.fromJson(Map<String, dynamic> j) => UpcomingPlan(
    plan: Plan.fromJson(_map(j['plan']) ?? const {}),
    startsAt: _date(j['startsAt']),
    autoRenew: j['autoRenew'] == true,
  );
}

/// A rented (has [expiresAt]) or bought title.
class OwnedTitle {
  const OwnedTitle({required this.card, this.since, this.expiresAt});
  final TitleCard card;
  final DateTime? since, expiresAt;

  static List<OwnedTitle> listFrom(Object? json, String sinceKey) => [
    for (final j in _maps(json))
      if (_map(j['title'])?['id'] is String)
        OwnedTitle(
          card: TitleCard.fromJson(j['title'] as Map<String, dynamic>),
          since: _date(j[sinceKey]),
          expiresAt: _date(j['expiresAt']),
        ),
  ];
}

/// `GET /me/entitlements`: what the account can watch, whatever platform it was bought on.
class Entitlements {
  const Entitlements({this.subscription, this.upcoming, this.rentals = const [], this.purchases = const []});
  final Subscription? subscription;
  final UpcomingPlan? upcoming;
  final List<OwnedTitle> rentals, purchases;

  /// Changes when anything was bought, changed, extended or ended.
  String get fingerprint => [
    subscription?.plan.id,
    subscription?.endsAt?.toUtc(),
    upcoming?.plan.id,
    for (final t in [...rentals, ...purchases]) '${t.card.id} ${t.expiresAt?.toUtc()}',
  ].join('|');

  factory Entitlements.fromJson(Map<String, dynamic> j) {
    final sub = _map(j['subscription']), next = _map(j['upcoming']);
    return Entitlements(
      subscription: sub == null ? null : Subscription.fromJson(sub),
      upcoming: next == null ? null : UpcomingPlan.fromJson(next),
      rentals: OwnedTitle.listFrom(j['rentals'], 'rentedAt'),
      purchases: OwnedTitle.listFrom(j['purchases'], 'purchasedAt'),
    );
  }
}

/// `details.options` of `402 PAYMENT_REQUIRED`: the ways to unlock a title.
class PaywallOptions {
  const PaywallOptions({this.subscription = false, this.rentPrice, this.rentWindowHours, this.buyPrice});
  final bool subscription;
  final num? rentPrice, buyPrice;
  final int? rentWindowHours;

  bool get canRent => rentPrice != null;
  bool get canBuy => buyPrice != null;
  bool get isEmpty => !subscription && !canRent && !canBuy;

  /// "Subscribe, rent for ₹49 · 48 h, or buy for ₹149": the big screen only tells.
  String get sentence {
    final parts = [
      if (subscription) 'subscribe',
      if (canRent) 'rent for ${rupees(rentPrice!)}${rentWindowHours == null ? '' : ' ($rentWindowHours h)'}',
      if (canBuy) 'buy for ${rupees(buyPrice!)}',
    ];
    if (parts.isEmpty) return '';
    final text = parts.length < 2 ? parts.join() : '${parts.sublist(0, parts.length - 1).join(', ')} or ${parts.last}';
    return '${text[0].toUpperCase()}${text.substring(1)}';
  }

  String get rentLabel => 'Rent for ${rupees(rentPrice!)}${rentWindowHours == null ? '' : ' · $rentWindowHours h'}';
  String get buyLabel => 'Buy for ${rupees(buyPrice!)}';

  /// [details]: `ApiException.details` of the play call.
  factory PaywallOptions.fromDetails(Map<String, dynamic>? details) {
    final o = _map(details?['options']) ?? const {};
    final rent = _map(o['rent']), buy = _map(o['buy']);
    return PaywallOptions(
      subscription: o['subscription'] == true,
      rentPrice: rent?['price'] as num?,
      rentWindowHours: _int(rent?['windowHours']),
      buyPrice: buy?['price'] as num?,
    );
  }
}

// ---------------------------------------------------------------- checkout

class PriceBreakdown {
  const PriceBreakdown({
    this.listPrice = 0,
    this.discount = 0,
    this.tax = 0,
    this.total = 0,
    this.gstRate = 18,
    this.pricesIncludeGst = true,
  });
  final num listPrice, discount, tax, total, gstRate;
  final bool pricesIncludeGst;

  factory PriceBreakdown.fromJson(Map<String, dynamic> j) => PriceBreakdown(
    listPrice: (j['listPrice'] as num?) ?? 0,
    discount: (j['discount'] as num?) ?? 0,
    tax: (j['tax'] as num?) ?? 0,
    total: (j['total'] as num?) ?? 0,
    gstRate: (j['gstRate'] as num?) ?? 18,
    pricesIncludeGst: j['pricesIncludeGst'] != false,
  );
}

/// Answer of `/checkout/subscription`, `/checkout/rent`, `/checkout/buy` and
/// `/subscriptions/change`.
class Checkout {
  const Checkout({
    required this.paymentId,
    required this.status,
    this.amount = 0,
    this.breakdown,
    this.autoRenew = false,
    this.trialDays = 0,
    this.nextChargeAt,
    this.renewalAmount,
    this.coinsUsed = 0,
    this.coinDiscount = 0,
    this.options = const {},
    this.change,
  });

  /// Our id, for `/checkout/verify`.
  final String paymentId, status;
  final num amount;
  final PriceBreakdown? breakdown;
  final bool autoRenew;
  final int trialDays;
  final DateTime? nextChargeAt;
  final num? renewalAmount;

  /// Coins spent on this payment and what they took off, in rupees.
  final int coinsUsed;
  final num coinDiscount;

  /// Razorpay's options: passed to Razorpay unchanged.
  final Map<String, dynamic> options;

  /// Plan changes only.
  final PlanChange? change;

  /// Nothing to pay: access is already there.
  bool get isGranted => status == 'granted';
  num get total => breakdown?.total ?? amount;

  /// "₹99 today, then ₹99 every month from 20 Jan".
  String summary(PlanPeriod? period) {
    final now = total > 0 ? '${rupees(total)} today' : 'Nothing to pay today';
    final trial = trialDays > 0 ? '$trialDays-day free trial. ' : '';
    if (!autoRenew || renewalAmount == null) return '$trial$now';
    final every = period == null ? '' : ' every ${period.unit}';
    final from = nextChargeAt == null ? '' : ' from ${shortDate(nextChargeAt!)}';
    return '$trial$now, then ${rupees(renewalAmount!)}$every$from';
  }

  factory Checkout.fromJson(Map<String, dynamic> j) {
    final b = _map(j['breakdown']), c = _map(j['change']);
    return Checkout(
      paymentId: '${j['paymentId']}',
      status: (j['status'] as String?) ?? 'pending',
      amount: (j['amount'] as num?) ?? 0,
      breakdown: b == null ? null : PriceBreakdown.fromJson(b),
      autoRenew: j['autoRenew'] == true,
      trialDays: _int(j['trialDays']) ?? 0,
      nextChargeAt: _date(j['nextChargeAt']),
      renewalAmount: j['renewalAmount'] as num?,
      coinsUsed: _int(j['coinsUsed']) ?? 0,
      coinDiscount: (j['coinDiscount'] as num?) ?? 0,
      options: _map(j['checkout']) ?? const {},
      change: c == null ? null : PlanChange.fromJson(c),
    );
  }
}

/// `GET /subscriptions/change/preview`.
class PlanChange {
  const PlanChange({
    required this.isUpgrade,
    this.credit = 0,
    this.chargeNow = 0,
    this.effectiveAt,
    this.autoRenew = false,
    this.newPlanUntil,
    this.nextChargeAt,
    this.renewalAmount,
    this.message = '',
  });

  /// Upgrades start now; downgrades when the current paid period ends.
  final bool isUpgrade;
  final num credit, chargeNow;
  final DateTime? effectiveAt, newPlanUntil, nextChargeAt;
  final bool autoRenew;
  final num? renewalAmount;

  /// Ready to show.
  final String message;

  factory PlanChange.fromJson(Map<String, dynamic> j) => PlanChange(
    isUpgrade: j['type'] == 'upgrade',
    credit: (j['credit'] as num?) ?? 0,
    chargeNow: (j['chargeNow'] as num?) ?? 0,
    effectiveAt: _date(j['effectiveAt']),
    autoRenew: j['autoRenew'] == true,
    newPlanUntil: _date(j['newPlanUntil']),
    nextChargeAt: _date(j['nextChargeAt']),
    renewalAmount: j['renewalAmount'] as num?,
    message: (j['message'] as String?) ?? '',
  );
}

/// `POST /coupons/validate`. The coupon can be used if the call succeeds; the price to
/// pay always comes from the checkout (coins and taxes change it).
class CouponPreview {
  const CouponPreview({required this.code, this.type, this.discount, this.finalPrice, this.trialDays, this.message});
  final String code;

  /// `percent`, `amount` or `free_trial`.
  final String? type;
  final num? discount, finalPrice;
  final int? trialDays;

  /// Ready to show, when the server sends it.
  final String? message;

  String get line {
    if (message != null && message!.isNotEmpty) return message!;
    if (trialDays != null && trialDays! > 0) return '$code applied: $trialDays days free';
    if (discount != null && discount! > 0) return '$code applied: ${rupees(discount!)} off the first period';
    return '$code applied';
  }

  factory CouponPreview.fromJson(String code, Map<String, dynamic> j) {
    return CouponPreview(
      code: (j['code'] as String?) ?? code,
      type: j['type'] as String?,
      discount: j['discount'] as num?,
      finalPrice: j['finalPrice'] as num?,
      trialDays: _int(j['trialDays']),
      message: j['message'] as String?,
    );
  }
}

// ---------------------------------------------------------------- account screens

/// `GET /me/autopay` (null when there is none).
class Autopay {
  const Autopay({
    this.planName,
    this.status,
    this.renews = false,
    this.nextChargeAt,
    this.renewalAmount,
    this.accessUntil,
  });
  final String? planName, status;
  final bool renews;
  final DateTime? nextChargeAt, accessUntil;
  final num? renewalAmount;

  factory Autopay.fromJson(Map<String, dynamic> j) {
    final plan = j['plan'];
    return Autopay(
      planName: plan is Map ? plan['name'] as String? : plan as String?,
      status: j['status'] as String?,
      renews: j['renews'] == true,
      nextChargeAt: _date(j['nextChargeAt']),
      renewalAmount: j['renewalAmount'] as num?,
      accessUntil: _date(j['accessUntil']),
    );
  }
}

/// One row of `GET /me/billing`.
class BillingEntry {
  const BillingEntry({
    required this.id,
    this.item = '',
    this.kind,
    this.purpose,
    this.status = '',
    this.amount = 0,
    this.tax = 0,
    this.discount = 0,
    this.refunded = 0,
    this.method,
    this.invoiceNumber,
    this.hasInvoice = false,
    this.failureReason,
    this.paidAt,
    this.createdAt,
  });

  final String id, item, status;
  final String? kind, purpose, method, invoiceNumber, failureReason;
  final num amount, tax, discount, refunded;

  /// ₹0 rows (trials, changes covered by credit) have no invoice.
  final bool hasInvoice;
  final DateTime? paidAt, createdAt;

  String? get purposeLabel => switch (purpose) {
    'new' || null => null,
    'renewal' => 'Renewal',
    'trial' => 'Free trial',
    'upgrade' => 'Upgrade',
    'downgrade' => 'Downgrade',
    final p => p,
  };

  String? get kindLabel => switch (kind) {
    'subscription' => 'Plan',
    'rental' => 'Rental',
    'purchase' => 'Purchase',
    _ => null,
  };

  String get statusLabel => switch (status) {
    'created' => 'Not finished',
    'paid' => 'Paid',
    'failed' => 'Failed',
    'refunded' => 'Refunded',
    'partially_refunded' => 'Partly refunded',
    _ => status,
  };

  factory BillingEntry.fromJson(Map<String, dynamic> j) {
    final item = j['item'];
    final refunded = j['refunded'];
    return BillingEntry(
      id: '${j['id']}',
      item: item is Map ? '${item['name'] ?? item['title'] ?? ''}' : (item as String?) ?? '',
      kind: j['kind'] as String?,
      purpose: j['purpose'] as String?,
      status: (j['status'] as String?) ?? '',
      amount: (j['amount'] as num?) ?? 0,
      tax: (j['tax'] as num?) ?? 0,
      discount: (j['discount'] as num?) ?? 0,
      refunded: refunded is num ? refunded : 0,
      method: j['method'] as String?,
      invoiceNumber: j['invoiceNumber'] as String?,
      hasInvoice: j['hasInvoice'] == true,
      failureReason: j['failureReason'] as String?,
      paidAt: _date(j['paidAt']),
      createdAt: _date(j['createdAt']),
    );
  }
}

class BillingPage {
  const BillingPage({this.items = const [], this.page = 1, this.hasMore = false});
  final List<BillingEntry> items;
  final int page;
  final bool hasMore;

  factory BillingPage.fromJson(Map<String, dynamic> j) {
    final page = _int(j['page']) ?? 1, limit = _int(j['limit']) ?? 20;
    return BillingPage(
      items: [for (final e in _maps(j['items'])) BillingEntry.fromJson(e)],
      page: page,
      hasMore: page * limit < (_int(j['total']) ?? 0),
    );
  }
}
