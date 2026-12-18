import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/catalogue/catalogue_repository.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_rails.dart';
import 'tv_details_screen.dart';

/// Search with an on-screen keyboard (no text field — remotes have no keyboard).
class TvSearchPage extends StatefulWidget {
  const TvSearchPage({super.key});
  @override
  State<TvSearchPage> createState() => _TvSearchPageState();
}

class _TvSearchPageState extends State<TvSearchPage> {
  String _q = '';
  List<Media> _results = catalogue.isLive ? const [] : tvCatalog;
  String? _message;
  Timer? _debounce;
  int _reqId = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _setQuery(String q) {
    setState(() => _q = q);
    _debounce?.cancel();
    // Bundled search is instant; the API waits for a pause between key presses.
    if (catalogue.isLive) {
      _debounce = Timer(const Duration(milliseconds: 400), _run);
    } else {
      _run();
    }
  }

  /// Empty → recommendations; else `GET /search` (2+ letters on the API).
  Future<void> _run() async {
    final id = ++_reqId;
    final q = _q.trim();
    try {
      final items = q.isEmpty
          ? await catalogue.recommendations()
          : (catalogue.isLive && q.length < 2)
          ? const <Media>[]
          : (await catalogue.search(q)).items;
      if (mounted && id == _reqId) {
        setState(() {
          _results = items;
          _message = null;
        });
      }
    } on ApiException catch (e) {
      if (!mounted || id != _reqId) return;
      setState(
        () => _message = e.code == 'RATE_LIMITED'
            ? 'Too many searches. Try again in ${e.retryAfter ?? 60} s.'
            : e.message,
      );
    }
  }

  static const _keys = [
    'A', 'B', 'C', 'D', 'E', 'F', //
    'G', 'H', 'I', 'J', 'K', 'L',
    'M', 'N', 'O', 'P', 'Q', 'R',
    'S', 'T', 'U', 'V', 'W', 'X',
    'Y', 'Z', '1', '2', '3', '4',
    '5', '6', '7', '8', '9', '0',
  ];

  Widget _key(String label, VoidCallback onSelect, {double width = 76, IconData? icon, bool autofocus = false}) =>
      TvFocusable(
        autofocus: autofocus,
        scale: 1.12,
        radius: 8,
        onSelect: onSelect,
        child: Container(
          width: width,
          height: 64,
          alignment: Alignment.center,
          color: AppColors.surface,
          child: icon != null ? Icon(icon, size: 30, color: AppColors.text) : Text(label, style: TvText.bodyStrong),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Padding(
      padding: const EdgeInsets.fromLTRB(TvSize.safeX, 40, 0, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FocusTraversalGroup(
            child: SizedBox(
              width: 600,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 584,
                    height: 72,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: AppColors.gold.withValues(alpha: 0.6), width: 3)),
                    ),
                    child: Text(
                      _q.isEmpty ? 'Search titles, genres, cast' : _q,
                      style: _q.isEmpty ? TvText.body : TvText.h2,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _keys.length; i++)
                        _key(_keys[i], () => _setQuery(_q + _keys[i]), autofocus: i == 0),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _key('Space', () => _setQuery('$_q '), width: 240),
                      const SizedBox(width: 8),
                      _key(
                        '',
                        () => _setQuery(_q.isEmpty ? '' : _q.substring(0, _q.length - 1)),
                        width: 160,
                        icon: Icons.backspace_outlined,
                      ),
                      const SizedBox(width: 8),
                      _key('Clear', () => _setQuery(''), width: 120),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: FocusTraversalGroup(
              child: results.isEmpty || _message != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Text(_message ?? (_q.trim().isEmpty ? '' : 'No titles match "$_q".'), style: TvText.body),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, TvSize.safeX, TvSize.safeY),
                      clipBehavior: Clip.none,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: TvSize.gap,
                        crossAxisSpacing: TvSize.gap,
                        childAspectRatio: 2 / 3,
                      ),
                      itemCount: results.length,
                      itemBuilder: (_, i) => TvFocusable(
                        onSelect: () => Navigator.of(context).push(TvDetailsScreen.route(results[i])),
                        child: TvArt(media: results[i], portrait: true),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
