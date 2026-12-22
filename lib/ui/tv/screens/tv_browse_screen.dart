import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/catalogue/catalogue_repository.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/art_image.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_page.dart';
import '../widgets/tv_rails.dart';
import 'tv_details_screen.dart';

/// Category / genre grid (`GET /browse`); more loads as the remote nears the end.
class TvBrowseScreen extends StatefulWidget {
  const TvBrowseScreen({super.key, required this.title, required this.filter});
  final String title;
  final BrowseFilter filter;

  static Route<void> route(String title, BrowseFilter f) => tvRoute(TvBrowseScreen(title: title, filter: f));

  @override
  State<TvBrowseScreen> createState() => _TvBrowseScreenState();
}

class _TvBrowseScreenState extends State<TvBrowseScreen> {
  static const _sorts = {'newest': 'Newest', 'release': 'Release date', 'title': 'A to Z'};
  late BrowseFilter _filter = widget.filter.copyWith(sort: 'newest');
  final _items = <Media>[];
  String? _heading, _error;
  int _page = 0, _run = 0;
  bool _hasMore = true, _loading = false;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    if (_loading || !_hasMore) return;
    final run = _run;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await catalogue.browse(_filter, page: _page + 1);
      if (!mounted || run != _run) return;
      setState(() {
        _items.addAll(r.items);
        _page = r.page;
        _hasMore = r.hasMore;
        _heading = r.heading ?? _heading;
      });
    } on ApiException catch (e) {
      if (mounted && run == _run) setState(() => _error = e.message);
    } finally {
      if (mounted && run == _run) setState(() => _loading = false);
    }
  }

  void _set(BrowseFilter f) {
    setState(() {
      _filter = f;
      _run++;
      _items.clear();
      _page = 0;
      _hasMore = true;
      _loading = false;
    });
    _more();
  }

  void _nextSort() {
    final keys = _sorts.keys.toList();
    _set(_filter.copyWith(sort: keys[(keys.indexOf(_filter.sort!) + 1) % keys.length]));
  }

  void _nextType() => _set(switch (_filter.type) {
    null => _filter.copyWith(type: TitleType.movie),
    TitleType.movie => _filter.copyWith(type: TitleType.series),
    _ => _filter.copyWith(clear: {'type'}),
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(TvSize.safeX, 60, TvSize.safeX, 24),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(child: Text(_heading ?? widget.title, style: TvText.h1)),
                TvButton(
                  label: switch (_filter.type) {
                    null => 'Movies & shows',
                    TitleType.movie => 'Movies',
                    _ => 'Shows',
                  },
                  autofocus: true,
                  onSelect: _nextType,
                ),
                const SizedBox(width: 20),
                TvButton(label: 'Sort: ${_sorts[_filter.sort]}', onSelect: _nextSort),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: TvSize.gap,
              crossAxisSpacing: TvSize.gap,
              childAspectRatio: 2 / 3,
            ),
            itemCount: _items.length,
            itemBuilder: (_, i) => TvFocusable(
              onFocus: i >= _items.length - 14 ? _more : null,
              onSelect: () => Navigator.of(context).push(TvDetailsScreen.route(_items[i])),
              child: TvArt(media: _items[i], portrait: true),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(TvSize.safeX),
          sliver: SliverToBoxAdapter(
            child: _loading || _error != null
                ? TvLoading(error: _error, onRetry: _more)
                : _items.isEmpty
                ? Text('No titles here yet.', style: TvText.body)
                : const SizedBox.shrink(),
          ),
        ),
      ],
    ),
  );
}

/// Cast & crew page (`GET /people/{id}`): photo, bio and their titles.
class TvPersonScreen extends StatefulWidget {
  const TvPersonScreen({super.key, required this.id, required this.name});
  final String id, name;

  @override
  State<TvPersonScreen> createState() => _TvPersonScreenState();
}

class _TvPersonScreenState extends State<TvPersonScreen> {
  PersonView? _view;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final v = await catalogue.person(widget.id);
      if (mounted) setState(() => _view = v);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _view, photo = v?.person.photoUrl, bio = v?.person.bio;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 80),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (photo != null) ...[
                  ClipOval(child: SizedBox(width: 240, height: 240, child: ArtImage(photo))),
                  const SizedBox(width: 48),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(v?.person.name ?? widget.name, style: TvText.display),
                      const SizedBox(height: 16),
                      if (bio != null) Text(bio, maxLines: 6, overflow: TextOverflow.ellipsis, style: TvText.body),
                      if (v == null) TvLoading(error: _error, onRetry: _load),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 48),
          if (v != null)
            TvRail(
              title: 'Movies & shows',
              items: v.titles,
              autofocusFirst: true,
              onOpen: (m) => Navigator.of(context).push(TvDetailsScreen.route(m)),
            ),
        ],
      ),
    );
  }
}
