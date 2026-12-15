import 'package:flutter/material.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/poster_art.dart';
import '../widgets/rails.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.catalog, this.accent = AppColors.gold});
  final List<Media>? catalog;
  final Color accent;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final all = widget.catalog ?? tvCatalog;
    final results = _q.isEmpty ? all : all.where((m) => m.title.toLowerCase().contains(_q.toLowerCase())).toList();

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.page, top + 12, Gap.page, 8),
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.stroke),
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                const Icon(Icons.search_rounded, color: AppColors.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    style: AppText.bodyStrong,
                    cursorColor: widget.accent,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      hintText: 'Search shows, movies, sports…',
                      hintStyle: AppText.body,
                    ),
                  ),
                ),
                const Icon(Icons.mic_none_rounded, color: AppColors.textMuted),
                const SizedBox(width: 12),
              ],
            ),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _q.isEmpty
                ? ListView.builder(
                    key: const ValueKey('rec'),
                    padding: const EdgeInsets.only(bottom: 120),
                    itemCount: results.length + 1,
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, 10),
                          child: Text('Recommended for You', style: AppText.railTitle),
                        );
                      }
                      final m = results[i - 1];
                      return Pressable(
                        scale: 0.98,
                        onTap: () => openDetails(context, m),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 4),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: SizedBox(
                                  width: 140,
                                  height: 78,
                                  child: PosterArt(media: m, landscape: true, titleSize: 15),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(m.title, style: AppText.bodyStrong)),
                              Icon(Icons.play_circle_outline_rounded, size: 34, color: widget.accent),
                            ],
                          ),
                        ),
                      );
                    },
                  )
                : results.isEmpty
                ? Center(
                    key: const ValueKey('empty'),
                    child: Text('No results for "$_q"', style: AppText.body),
                  )
                : GridView.builder(
                    key: const ValueKey('grid'),
                    padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 120),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.7,
                    ),
                    itemCount: results.length,
                    itemBuilder: (_, i) => PosterCard(media: results[i]),
                  ),
          ),
        ),
      ],
    );
  }
}
