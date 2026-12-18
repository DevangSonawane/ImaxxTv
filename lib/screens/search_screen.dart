import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import '../widgets/filter_bar.dart';
import '../widgets/poster_art.dart';
import '../widgets/rails.dart';
import 'person_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.catalog, this.accent = AppColors.gold});
  final List<Media>? catalog;
  final Color accent;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';
  Timer? _debounce;
  int _reqId = 0;

  /// Catalogue API mode (TV world). Bites passes its own [SearchScreen.catalog].
  bool get _api => widget.catalog == null;

  List<Media> _recommended = const [];
  SuggestView? _suggest;
  SearchView? _results;
  final _more = <Media>[];
  bool _submitted = false, _loading = false;
  BrowseFilter _filter = const BrowseFilter();
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_api) {
      catalogue
          .recommendations()
          .then((r) => mounted ? setState(() => _recommended = r) : null)
          .catchError((_) => mounted ? setState(() => _recommended = tvCatalog) : null);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String v) {
    setState(() {
      _q = v;
      _submitted = false;
      _error = null;
    });
    if (!_api) return;
    _debounce?.cancel();
    // Bundled search is instant; type-ahead waits for a ~250 ms pause.
    _debounce = Timer(const Duration(milliseconds: 250), catalogue.isLive ? _runSuggest : _submit);
  }

  Future<void> _runSuggest() async {
    final id = ++_reqId;
    try {
      final s = await catalogue.suggest(_q);
      if (mounted && id == _reqId && !_submitted) setState(() => _suggest = s);
    } on ApiException catch (e) {
      if (mounted && id == _reqId) setState(() => _error = _message(e));
    }
  }

  /// `GET /search` on submit (q needs 2+ characters on the API).
  Future<void> _submit([String? _]) async {
    if (!_api) return;
    _debounce?.cancel();
    final id = ++_reqId;
    setState(() {
      _submitted = true;
      _loading = true;
      _more.clear();
    });
    try {
      final r = await catalogue.search(_q, filter: _filter);
      if (mounted && id == _reqId) setState(() => _results = r);
    } on ApiException catch (e) {
      if (mounted && id == _reqId) setState(() => _error = _message(e));
    } finally {
      if (mounted && id == _reqId) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    final r = _results;
    if (r == null || !r.hasMore || _loading) return;
    setState(() => _loading = true);
    try {
      final next = await catalogue.search(_q, page: r.page + 1, filter: _filter);
      if (!mounted) return;
      setState(() {
        _more.addAll(next.items);
        _results = SearchView(
          items: r.items,
          people: r.people,
          total: next.total,
          page: next.page,
          hasMore: next.hasMore,
        );
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _message(ApiException e) => switch (e.code) {
    'RATE_LIMITED' => 'Too many searches. Try again in ${e.retryAfter ?? 60} s.',
    'VALIDATION_ERROR' => 'Type at least 2 letters.',
    _ => e.message,
  };

  Widget _peopleRow(List<PersonRef> people) => SizedBox(
    height: 112,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
      itemCount: people.length,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (_, i) {
        final p = people[i];
        return Pressable(
          onTap: () => openPerson(context, p.id, name: p.name),
          child: SizedBox(
            width: 76,
            child: Column(
              children: [
                ClipOval(
                  child: SizedBox(
                    width: 68,
                    height: 68,
                    child: p.photoUrl == null
                        ? const ColoredBox(
                            color: AppColors.surfaceHigh,
                            child: Icon(Icons.person_rounded, size: 40, color: AppColors.textMuted),
                          )
                        : ArtImage(p.photoUrl!),
                  ),
                ),
                const SizedBox(height: 6),
                Text(p.name, style: AppText.caption, maxLines: 2, textAlign: TextAlign.center),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _row(Media m) => Pressable(
    scale: 0.98,
    onTap: () => openDetails(context, m),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 4),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(width: 140, height: 78, child: PosterArt(media: m, landscape: true, titleSize: 15)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(m.title, style: AppText.bodyStrong)),
          Icon(Icons.play_circle_outline_rounded, size: 34, color: widget.accent),
        ],
      ),
    ),
  );

  Widget _grid(List<Media> items, {Key? key, List<PersonRef> people = const []}) =>
      NotificationListener<ScrollNotification>(
        key: key,
        onNotification: (n) {
          if (n.metrics.extentAfter < 400) _loadMore();
          return false;
        },
        child: CustomScrollView(
          slivers: [
            if (people.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, 10),
                  child: Text('Cast & crew', style: AppText.railTitle),
                ),
              ),
              SliverToBoxAdapter(child: _peopleRow(people)),
            ],
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 120),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.7,
                ),
                itemCount: items.length,
                itemBuilder: (_, i) => PosterCard(media: items[i]),
              ),
            ),
          ],
        ),
      );

  Widget _body() {
    if (!_api) {
      final all = widget.catalog!;
      final q = _q.toLowerCase();
      final results = q.isEmpty ? all : all.where((m) => m.title.toLowerCase().contains(q)).toList();
      if (_q.isEmpty) return _recommendedList(results);
      if (results.isEmpty) return _empty();
      return _grid(results, key: const ValueKey('grid'));
    }
    if (_q.trim().isEmpty) return _recommendedList(_recommended);
    if (_error != null) {
      return Center(
        key: const ValueKey('error'),
        child: Text(_error!, style: AppText.body),
      );
    }
    if (_submitted) {
      final r = _results;
      if (r == null || (_loading && r.items.isEmpty)) {
        return const Center(
          key: ValueKey('loading'),
          child: CircularProgressIndicator(color: AppColors.gold),
        );
      }
      if (r.items.isEmpty && r.people.isEmpty) return _empty();
      return _grid([...r.items, ..._more], key: ValueKey('grid-${r.hashCode}'), people: r.people);
    }
    final s = _suggest;
    if (s == null) return const SizedBox.shrink(key: ValueKey('none'));
    return ListView(
      key: const ValueKey('suggest'),
      padding: const EdgeInsets.only(bottom: 120, top: 8),
      children: [
        if (s.people.isNotEmpty) _peopleRow(s.people),
        for (final m in s.titles) _row(m),
        Padding(
          padding: const EdgeInsets.all(Gap.page),
          child: CtaButton(label: 'See all results', icon: Icons.search_rounded, primary: false, onTap: _submit),
        ),
      ],
    );
  }

  Widget _empty() => Center(
    key: const ValueKey('empty'),
    child: Text('No results for "$_q"', style: AppText.body),
  );

  Widget _recommendedList(List<Media> items) => ListView.builder(
    key: const ValueKey('rec'),
    padding: const EdgeInsets.only(bottom: 120),
    itemCount: items.length + 1,
    itemBuilder: (_, i) {
      if (i == 0) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, 10),
          child: Text('Recommended for You', style: AppText.railTitle),
        );
      }
      return _row(items[i - 1]);
    },
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;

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
                    onChanged: _onChanged,
                    onSubmitted: _submit,
                    textInputAction: TextInputAction.search,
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
        // Filters on the results (genre slug, language code, type, year — as on /search).
        if (_api && _submitted && _q.trim().isNotEmpty)
          FilterBar(
            filter: _filter,
            onChanged: (f) {
              setState(() => _filter = f);
              _submit();
            },
          ),
        Expanded(
          child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: _body()),
        ),
      ],
    );
  }
}
