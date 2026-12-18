import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../core/catalogue/catalogue_repository.dart';
import '../../../data/mock_data.dart';
import '../tv_theme.dart';
import '../widgets/tv_rails.dart';
import 'tv_details_screen.dart';

/// "My Space" on the big screen: continue watching, my list and history
/// (`/me/continue-watching`, `/me/watchlist`, `/me/history`) for the profile.
class TvMyListPage extends StatefulWidget {
  const TvMyListPage({super.key});

  @override
  State<TvMyListPage> createState() => _TvMyListPageState();
}

class _TvMyListPageState extends State<TvMyListPage> {
  List<Media> _continue = const [], _myList = const [], _history = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (!catalogue.isLive) {
      // Bundled: show at once so the first frame already has focusable cards.
      _continue = tvCatalog.where((m) => m.progress > 0).toList();
      _myList = catalogue.bundledWatchlist;
    }
    _load();
  }

  Future<void> _load() async {
    final r = await Future.wait([
      catalogue.continueWatching().catchError((_) => _continue),
      catalogue.watchlist().catchError((_) => _myList),
      catalogue.history().catchError((_) => _history),
    ]);
    if (!mounted) return;
    setState(() {
      _continue = r[0];
      _myList = r[1];
      _history = catalogue.isLive ? r[2] : const [];
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    void open(Media m) => Navigator.of(context).push(TvDetailsScreen.route(m));
    final empty = _loaded && _continue.isEmpty && _myList.isEmpty && _history.isEmpty;
    return ListView(
      scrollCacheExtent: const ScrollCacheExtent.pixels(2000),
      padding: const EdgeInsets.only(top: 40, bottom: TvSize.safeY * 2),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: TvSize.safeX, bottom: 24),
          child: Text('My Space', style: TvText.h1),
        ),
        if (empty)
          Padding(
            padding: const EdgeInsets.only(left: TvSize.safeX),
            child: Text(
              catalogue.hasProfile ? 'Titles you save or start watching show up here.' : 'Sign in to see your list.',
              style: TvText.body,
            ),
          ),
        TvRail(
          title: 'Continue Watching',
          style: TvRailStyle.wide,
          items: _continue,
          onOpen: open,
          autofocusFirst: true,
        ),
        TvRail(title: 'My List', items: _myList, onOpen: open, autofocusFirst: _continue.isEmpty),
        TvRail(title: 'Watch History', items: _history, onOpen: open),
      ],
    );
  }
}
