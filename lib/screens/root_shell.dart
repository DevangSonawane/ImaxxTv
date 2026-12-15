import 'package:flutter/material.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/floating_nav.dart';
import '../widgets/world_switcher.dart';
import 'bites/bites_home_screen.dart';
import 'clips/clips_screen.dart';
import 'my_space_screen.dart';
import 'search_screen.dart';
import 'tv/tv_home_screen.dart';

/// Hosts the two worlds. Each world has its own tabs and its own bottom nav;
/// tapping the top switcher swaps both (like JioHotstar ↔ Tadka).
class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  World _world = World.tv;
  int _tvTab = 0;
  int _bitesTab = 0;

  static const _tvNav = [
    NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    NavItem(Icons.smart_display_outlined, Icons.smart_display_rounded, 'Clips'),
    NavItem(Icons.search_rounded, Icons.search_rounded, 'Search'),
    NavItem(Icons.person_outline_rounded, Icons.person_rounded, 'My Space'),
  ];

  static const _bitesNav = [
    NavItem(Icons.bolt_outlined, Icons.bolt_rounded, 'Home'),
    NavItem(Icons.smart_display_outlined, Icons.smart_display_rounded, 'Clips'),
    NavItem(Icons.search_rounded, Icons.search_rounded, 'Search'),
    NavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  void _switchWorld(World w) {
    if (w == _world) return;
    setState(() => _world = w);
  }

  @override
  Widget build(BuildContext context) {
    final tv = _world == World.tv;
    final tab = tv ? _tvTab : _bitesTab;

    return PopScope(
      canPop: tv && _tvTab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          if (tab != 0) {
            tv ? _tvTab = 0 : _bitesTab = 0;
          } else {
            _world = World.tv;
          }
        });
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(a), child: child),
              ),
              child: tv
                  ? IndexedStack(
                      key: const ValueKey('tv'),
                      index: _tvTab,
                      children: [
                        TvHomeScreen(onWorldChanged: _switchWorld),
                        ClipsScreen(items: tvClips, active: tv && _tvTab == 1),
                        const SearchScreen(),
                        const MySpaceScreen(),
                      ],
                    )
                  : IndexedStack(
                      key: const ValueKey('bites'),
                      index: _bitesTab,
                      children: [
                        BitesHomeScreen(onWorldChanged: _switchWorld),
                        ClipsScreen(items: bitesCatalog, active: !tv && _bitesTab == 1, bites: true),
                        SearchScreen(catalog: bitesCatalog, accent: AppColors.ember),
                        const MySpaceScreen(gradient: AppColors.emberGradient),
                      ],
                    ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.4),
                      end: Offset.zero,
                    ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                    child: child,
                  ),
                ),
                child: FloatingNav(
                  key: ValueKey(_world),
                  items: tv ? _tvNav : _bitesNav,
                  index: tab,
                  accent: tv ? AppColors.gold : AppColors.ember,
                  onTap: (i) => setState(() => tv ? _tvTab = i : _bitesTab = i),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
