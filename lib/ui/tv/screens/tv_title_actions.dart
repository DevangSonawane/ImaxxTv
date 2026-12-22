import 'package:flutter/material.dart';

import '../../../core/account/support.dart';
import '../../../core/api/api_client.dart';
import '../../../core/catalogue/catalogue_repository.dart';
import '../../../data/mock_data.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_page.dart';

/// `409 SCREEN_LIMIT_REACHED`: stop another device. Pops with true to try again.
class TvScreenLimitScreen extends StatefulWidget {
  const TvScreenLimitScreen({super.key, required this.error});
  final ApiException error;

  static Route<bool> route(ApiException e) => tvRoute(TvScreenLimitScreen(error: e));

  @override
  State<TvScreenLimitScreen> createState() => _TvScreenLimitScreenState();
}

class _TvScreenLimitScreenState extends State<TvScreenLimitScreen> {
  late final _devices = ActiveDevice.listFrom(widget.error.details);
  bool _busy = false;

  Future<void> _stop(ActiveDevice d) async {
    if (_busy) return;
    _busy = true;
    try {
      await catalogue.api.releaseDevice(d.deviceId);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) tvNotice(context, e.message);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => TvPage(
    title: 'Too many screens',
    subtitle: 'Your plan\'s screens are all in use. Stop one to watch here.',
    children: [
      for (final (i, d) in _devices.indexed)
        TvRow(title: d.name, note: d.watching, value: 'Stop', autofocus: i == 0, onSelect: () => _stop(d)),
      TvRow(title: 'Try again', autofocus: _devices.isEmpty, onSelect: () => Navigator.of(context).pop(true)),
      TvRow(title: 'Not now', onSelect: () => Navigator.of(context).pop(false)),
    ],
  );
}

/// "Report a problem": pick a reason, OK sends it.
class TvReportScreen extends StatefulWidget {
  const TvReportScreen({super.key, required this.titleId, this.episodeId, required this.name});
  final String titleId, name;
  final String? episodeId;

  @override
  State<TvReportScreen> createState() => _TvReportScreenState();
}

class _TvReportScreenState extends State<TvReportScreen> {
  bool _busy = false;

  Future<void> _send(ReportReason r) async {
    if (_busy) return;
    _busy = true;
    try {
      await support.report(widget.titleId, r, episodeId: widget.episodeId);
      if (!mounted) return;
      tvNotice(context, 'Thanks, we\'ll look into it.');
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) tvNotice(context, e.message);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => TvPage(
    title: 'Report a problem',
    subtitle: widget.name,
    children: [
      for (final r in ReportReason.values)
        TvRow(title: r.label, autofocus: r == ReportReason.values.first, onSelect: () => _send(r)),
    ],
  );
}

/// Star rating; written reviews are for the phone. Pops with what changed.
class TvRatingScreen extends StatefulWidget {
  const TvRatingScreen({super.key, required this.media, this.mine});
  final Media media;
  final MyReview? mine;

  @override
  State<TvRatingScreen> createState() => _TvRatingScreenState();
}

class _TvRatingScreenState extends State<TvRatingScreen> {
  bool _busy = false;

  Future<void> _run(Future<({MyReview? mine, RatingSummary summary})> Function() call) async {
    if (_busy) return;
    _busy = true;
    try {
      final r = await call();
      if (mounted) Navigator.of(context).pop(r);
    } on ApiException catch (e) {
      if (mounted) tvNotice(context, e.message);
    } finally {
      _busy = false;
    }
  }

  /// Keeps the text of a review written on the phone.
  void _rate(int stars) => _run(() async {
    final r = await catalogue.rate(widget.media, stars, body: widget.mine?.body);
    return (mine: r.review, summary: r.summary);
  });

  void _remove() => _run(() async => (mine: null, summary: await catalogue.removeRating(widget.media)));

  @override
  Widget build(BuildContext context) => TvPage(
    title: 'Rate ${widget.media.title}',
    subtitle: 'To write a review, use the IMAXX app on your phone.',
    children: [
      Wrap(
        spacing: 20,
        children: [
          for (var i = 1; i <= 5; i++)
            TvButton(
              label: '$i',
              icon: i <= (widget.mine?.rating ?? 0) ? Icons.star_rounded : Icons.star_outline_rounded,
              autofocus: i == (widget.mine?.rating ?? 5),
              onSelect: () => _rate(i),
            ),
        ],
      ),
      const SizedBox(height: 40),
      if (widget.mine != null) TvRow(title: 'Remove my rating', onSelect: _remove),
      Text('1 = didn\'t like it, 5 = loved it', style: TvText.caption),
    ],
  );
}
