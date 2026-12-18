import 'package:flutter/material.dart';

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

  static const _keys = [
    'A', 'B', 'C', 'D', 'E', 'F', //
    'G', 'H', 'I', 'J', 'K', 'L',
    'M', 'N', 'O', 'P', 'Q', 'R',
    'S', 'T', 'U', 'V', 'W', 'X',
    'Y', 'Z', '1', '2', '3', '4',
    '5', '6', '7', '8', '9', '0',
  ];

  List<Media> get _results {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return tvCatalog;
    return tvCatalog
        .where(
          (m) =>
              m.title.toLowerCase().contains(q) ||
              m.genres.any((g) => g.toLowerCase().contains(q)) ||
              m.cast.any((c) => c.toLowerCase().contains(q)),
        )
        .toList();
  }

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
                        _key(_keys[i], () => setState(() => _q += _keys[i]), autofocus: i == 0),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _key('Space', () => setState(() => _q += ' '), width: 240),
                      const SizedBox(width: 8),
                      _key(
                        '',
                        () => setState(() => _q = _q.isEmpty ? '' : _q.substring(0, _q.length - 1)),
                        width: 160,
                        icon: Icons.backspace_outlined,
                      ),
                      const SizedBox(width: 8),
                      _key('Clear', () => setState(() => _q = ''), width: 120),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: FocusTraversalGroup(
              child: results.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Text('No titles match "$_q".', style: TvText.body),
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
