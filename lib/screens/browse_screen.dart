import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import '../widgets/filter_bar.dart';
import '../widgets/rails.dart';

void openBrowse(BuildContext context, {required String title, required BrowseFilter filter}) =>
    Navigator.of(context).push(SmoothRoute(BrowseScreen(title: title, filter: filter)));

/// "See all" / category / genre / language grid (`GET /browse`), paged as it scrolls.
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key, required this.title, required this.filter});
  final String title;
  final BrowseFilter filter;

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  final _items = <Media>[];
  String? _heading, _banner, _error;
  int _page = 0;
  bool _hasMore = true, _loading = false;
  late BrowseFilter _filter = widget.filter.copyWith(sort: widget.filter.sort ?? 'newest');
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    if (_loading || !_hasMore) return;
    final id = _loadId;
    setState(() => _loading = true);
    try {
      final r = await catalogue.browse(_filter, page: _page + 1);
      if (!mounted || id != _loadId) return;
      setState(() {
        _page = r.page;
        _items.addAll(r.items);
        _hasMore = r.hasMore;
        _heading = r.heading ?? _heading;
        _banner = r.bannerUrl ?? _banner;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && id == _loadId) {
        setState(
          () => _error = switch (e.code) {
            'CATEGORY_NOT_FOUND' || 'GENRE_NOT_FOUND' || 'LANGUAGE_NOT_FOUND' => 'This filter is no longer available.',
            _ => e.message,
          },
        );
      }
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  /// New sort or filter: start again from page 1.
  void _setFilter(BrowseFilter f) {
    setState(() {
      _filter = f;
      _loadId++;
      _items.clear();
      _page = 0;
      _hasMore = true;
      _loading = false;
    });
    _more();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 600) _more();
          return false;
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  if (_banner != null)
                    SizedBox(
                      height: top + 160,
                      width: double.infinity,
                      child: Opacity(opacity: 0.5, child: ArtImage(_banner!)),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(4, top + 4, Gap.page, 8),
                    child: Row(
                      children: [
                        IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
                        Expanded(child: Text(_heading ?? widget.title, style: AppText.h1)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 8),
                  children: [
                    for (final (id, label) in const [
                      ('newest', 'Newest'),
                      ('title', 'A–Z'),
                      ('release', 'Release year'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: Gap.s),
                        child: PillChip(
                          label: label,
                          selected: _filter.sort == id,
                          onTap: () => _setFilter(_filter.copyWith(sort: id)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: FilterBar(filter: _filter, showType: widget.filter.type == null, onChanged: _setFilter),
            ),
            if (_items.isEmpty && !_loading)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text(_error ?? 'Nothing here yet', style: AppText.body)),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 40),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.7,
                  ),
                  itemCount: _items.length,
                  itemBuilder: (_, i) => PosterCard(media: _items[i]),
                ),
              ),
            if (_loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(color: AppColors.gold)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
