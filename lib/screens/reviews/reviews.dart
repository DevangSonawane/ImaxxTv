import 'package:flutter/material.dart';

import '../../core/auth/session.dart';
import '../../core/catalogue/catalogue_repository.dart';
import '../../core/payments/models.dart' show shortDate;
import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import '../help/tickets_screen.dart' show LongField;
import '../payments/payment_widgets.dart';

/// What the title page shows after a rating was saved or removed.
typedef RatingChange = ({MyReview? mine, RatingSummary summary});

/// Five stars; tappable when [onPick] is set.
class Stars extends StatelessWidget {
  const Stars(this.rating, {super.key, this.size = 16, this.onPick});
  final num rating;
  final double size;
  final ValueChanged<int>? onPick;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= 5; i++)
        if (onPick == null)
          _star(i)
        else
          IconButton(tooltip: '$i ${i == 1 ? 'star' : 'stars'}', onPressed: () => onPick!(i), icon: _star(i)),
    ],
  );

  Widget _star(int i) => Icon(
    rating >= i
        ? Icons.star_rounded
        : rating >= i - 0.5
        ? Icons.star_half_rounded
        : Icons.star_outline_rounded,
    size: size,
    color: rating >= i - 0.5 ? AppColors.gold : AppColors.textDim,
  );
}

/// Rate and review a title. Null when nothing changed.
Future<RatingChange?> showRatingSheet(BuildContext context, Media m, MyReview? mine) {
  if (!m.fromApi) {
    showToast(context, 'Ratings aren\'t available for this title yet.');
    return Future.value();
  }
  if (session.activeProfile == null) {
    showToast(context, 'Sign in to rate ${m.title}.');
    return Future.value();
  }
  return showModalBottomSheet<RatingChange>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (_) => _RatingSheet(media: m, mine: mine),
  );
}

class _RatingSheet extends StatefulWidget {
  const _RatingSheet({required this.media, this.mine});
  final Media media;
  final MyReview? mine;

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  late int _rating = widget.mine?.rating ?? 0;
  late final _body = TextEditingController(text: widget.mine?.body);
  bool _busy = false;
  String? _error;

  bool get _kids => session.activeProfile?.isKids ?? false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _run(Future<RatingChange> Function() call, String done) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await call();
      if (!mounted) return;
      showToast(context, done);
      Navigator.of(context).pop(r);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    if (_rating == 0) return setState(() => _error = 'Tap a star first.');
    _run(() async {
      final r = await catalogue.rate(widget.media, _rating, body: _body.text);
      return (mine: r.review, summary: r.summary);
    }, 'Thanks for rating');
  }

  void _remove() =>
      _run(() async => (mine: null, summary: await catalogue.removeRating(widget.media)), 'Rating removed');

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Rate ${widget.media.title}', style: AppText.h1, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            if (_error != null) ErrorBanner(_error!),
            Center(child: Stars(_rating, size: 36, onPick: (i) => setState(() => _rating = i))),
            if (widget.mine?.status == 'hidden')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Your review is hidden while we check it.',
                  style: AppText.caption,
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 12),
            if (!_kids) LongField(controller: _body, label: 'Write a review (optional)', maxLength: 1000, lines: 3),
            AuthButton(label: 'Save', loading: _busy, onTap: _save),
            if (widget.mine != null)
              LinkText('Remove my rating', onTap: _busy ? null : _remove, color: AppColors.textMuted),
          ],
        ),
      ),
    ),
  );
}

/// Rating summary and written reviews, sortable; report someone's review.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key, required this.media});
  final Media media;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  ReviewSort _sort = ReviewSort.recent;
  bool _starsToo = false, _hasMore = false;
  List<Review>? _items;
  RatingSummary _summary = const RatingSummary();
  Object? _error;
  int _page = 0, _seq = 0;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  Future<void> _load(int page) async {
    final seq = ++_seq;
    setState(() => _error = null);
    try {
      final p = await catalogue.reviews(widget.media, sort: _sort, withText: !_starsToo, page: page);
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = [if (page > 1) ...?_items, ...p.items];
        _summary = p.summary;
        _page = page;
        _hasMore = p.hasMore;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e);
    }
  }

  void _change({ReviewSort? sort, bool? starsToo}) {
    setState(() {
      _sort = sort ?? _sort;
      _starsToo = starsToo ?? _starsToo;
      _items = null;
    });
    _load(1);
  }

  Future<void> _report(Review r) async {
    if (session.user == null) return showToast(context, 'Sign in to report a review.');
    final sent = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => _ReportReviewSheet(review: r),
    );
    if (sent == true && mounted) showToast(context, 'Thanks, we\'ll check this review.');
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return PaymentScaffold(
      title: 'Ratings & reviews',
      child: items == null
          ? LoadingOrError(error: _error, onRetry: () => _load(1))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                Text(widget.media.title, style: AppText.h1),
                const SizedBox(height: 10),
                _summaryCard(),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in ReviewSort.values)
                      PillChip(
                        label: s.label,
                        selected: s == _sort,
                        onTap: () => _change(sort: s),
                      ),
                    PillChip(
                      label: 'Include star-only',
                      selected: _starsToo,
                      onTap: () => _change(starsToo: !_starsToo),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty) Text('No reviews yet.', style: AppText.body),
                for (final r in items) _review(r),
                if (_error != null) ErrorBanner(friendlyError(_error!)),
                if (_hasMore) TextButton(onPressed: () => _load(_page + 1), child: const Text('Show more')),
              ],
            ),
    );
  }

  Widget _summaryCard() => PaymentCard(
    child: _summary.isEmpty
        ? Text('No ratings yet. Be the first.', style: AppText.body)
        : Row(
            children: [
              Column(
                children: [
                  Text(_summary.label, style: AppText.display),
                  Stars(_summary.average!, size: 14),
                  Text('${_summary.count} ${_summary.count == 1 ? 'rating' : 'ratings'}', style: AppText.caption),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  children: [
                    for (var s = 5; s >= 1; s--)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Text('$s', style: AppText.caption),
                            const SizedBox(width: 8),
                            Expanded(
                              child: LinearProgressIndicator(
                                value: (_summary.distribution[s] ?? 0) / _summary.count,
                                minHeight: 5,
                                borderRadius: BorderRadius.circular(3),
                                backgroundColor: AppColors.surfaceHigh,
                                color: AppColors.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
  );

  Widget _review(Review r) => PaymentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Stars(r.rating, size: 14),
            const Spacer(),
            if (!r.isMine && (r.body ?? '').isNotEmpty)
              IconButton(
                tooltip: 'Report review',
                visualDensity: VisualDensity.compact,
                onPressed: () => _report(r),
                icon: const Icon(Icons.flag_outlined, size: 18, color: AppColors.textDim),
              ),
          ],
        ),
        if ((r.body ?? '').isNotEmpty) Text(r.body!, style: AppText.body.copyWith(color: AppColors.text)),
        const SizedBox(height: 6),
        Text(
          [
            r.isMine ? 'You' : r.author,
            if (r.createdAt != null) shortDate(r.createdAt!, alwaysYear: true),
            if (r.edited) 'edited',
          ].join(' · '),
          style: AppText.caption,
        ),
      ],
    ),
  );
}

class _ReportReviewSheet extends StatefulWidget {
  const _ReportReviewSheet({required this.review});
  final Review review;

  @override
  State<_ReportReviewSheet> createState() => _ReportReviewSheetState();
}

class _ReportReviewSheetState extends State<_ReportReviewSheet> {
  static const _reasons = {
    'spam': 'Spam or advertising',
    'offensive': 'Offensive or hateful',
    'spoiler': 'Gives away the story',
    'other': 'Something else',
  };
  final _note = TextEditingController();
  String? _reason, _error;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) return setState(() => _error = 'Choose a reason.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await catalogue.api.reportReview(widget.review.id, reason, note: _note.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Report this review', style: AppText.h1),
          const SizedBox(height: 8),
          if (_error != null) ErrorBanner(_error!),
          for (final e in _reasons.entries)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(e.value, style: AppText.bodyStrong),
              trailing: _reason == e.key ? const Icon(Icons.check_rounded, color: AppColors.gold) : null,
              onTap: () => setState(() => _reason = e.key),
            ),
          LongField(controller: _note, label: 'Note (optional)', maxLength: 300, lines: 2),
          AuthButton(label: 'Report', loading: _busy, onTap: _send),
        ],
      ),
    ),
  );
}
