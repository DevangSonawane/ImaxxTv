import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/rails.dart';

enum MeList { watchlist, history }

void openMeList(BuildContext context, MeList kind) => Navigator.of(context).push(SmoothRoute(MeListScreen(kind: kind)));

/// "See all" for My List (`/me/watchlist`) or Watch History (`/me/history`), paged as it scrolls.
class MeListScreen extends StatefulWidget {
  const MeListScreen({super.key, required this.kind});
  final MeList kind;

  @override
  State<MeListScreen> createState() => _MeListScreenState();
}

class _MeListScreenState extends State<MeListScreen> {
  final _items = <Media>[];
  int _page = 0;
  bool _hasMore = true, _loading = false;
  String? _error;

  String get _title => widget.kind == MeList.watchlist ? 'My List' : 'Watch History';

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final next = _page + 1;
      final r = widget.kind == MeList.watchlist
          ? await catalogue.watchlistPage(page: next)
          : await catalogue.historyPage(page: next);
      if (!mounted) return;
      setState(() {
        _page = next;
        _items.addAll(r.items);
        _hasMore = r.hasMore;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// History only: long-press → remove (`DELETE /me/history/{id}`, also clears continue watching).
  Future<void> _remove(Media m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Remove ${m.title} from your history?', style: AppText.h2),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await catalogue.removeFromHistory(m);
      if (mounted) setState(() => _items.remove(m));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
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
              child: Padding(
                padding: EdgeInsets.fromLTRB(4, top + 4, Gap.page, 8),
                child: Row(
                  children: [
                    IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
                    Expanded(child: Text(_title, style: AppText.h1)),
                  ],
                ),
              ),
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
                  itemBuilder: (_, i) => widget.kind == MeList.history
                      ? GestureDetector(
                          onLongPress: () => _remove(_items[i]),
                          child: PosterCard(media: _items[i]),
                        )
                      : PosterCard(media: _items[i]),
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
