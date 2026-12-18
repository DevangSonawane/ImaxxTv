import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../data/mock_data.dart';
import '../tv_theme.dart';
import '../widgets/tv_rails.dart';
import 'tv_details_screen.dart';

/// "My Space" on the big screen: continue watching + saved titles.
/// TODO(api): read the profile's list and watch history from the backend.
class TvMyListPage extends StatelessWidget {
  const TvMyListPage({super.key});

  @override
  Widget build(BuildContext context) {
    void open(Media m) => Navigator.of(context).push(TvDetailsScreen.route(m));
    return ListView(
      scrollCacheExtent: const ScrollCacheExtent.pixels(2000),
      padding: const EdgeInsets.only(top: 40, bottom: TvSize.safeY * 2),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: TvSize.safeX, bottom: 24),
          child: Text('My Space', style: TvText.h1),
        ),
        TvRail(
          title: 'Continue Watching',
          style: TvRailStyle.wide,
          items: tvCatalog.where((m) => m.progress > 0).toList(),
          onOpen: open,
          autofocusFirst: true,
        ),
        TvRail(title: 'My List', items: tvCatalog.where((m) => m.original).toList(), onOpen: open),
      ],
    );
  }
}
