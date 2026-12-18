import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import 'screens/tv_home_page.dart';
import 'screens/tv_my_list_page.dart';
import 'screens/tv_search_page.dart';
import 'screens/tv_sign_in_page.dart';
import 'tv_theme.dart';

/// Big-screen app for Android TV / Google TV / Fire TV (and any Flutter TV
/// target). Shares lib/core + lib/data with the phone app; only the UI differs.
class TvApp extends StatelessWidget {
  const TvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IMAXX TV',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      // Remote keys behave the same on every platform: arrows always move
      // focus (web defaults would scroll instead), DPAD_CENTER activates.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.arrowUp): const DirectionalFocusIntent(TraversalDirection.up),
        const SingleActivator(LogicalKeyboardKey.arrowDown): const DirectionalFocusIntent(TraversalDirection.down),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): const DirectionalFocusIntent(TraversalDirection.left),
        const SingleActivator(LogicalKeyboardKey.arrowRight): const DirectionalFocusIntent(TraversalDirection.right),
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
      },
      builder: (context, child) => TvCanvas(child: child!),
      home: const TvShell(),
    );
  }
}

/// Top navigation (Home · Search · My Space · Account) over the current page.
/// Focusing a tab switches the page, like most TV apps.
class TvShell extends StatefulWidget {
  const TvShell({super.key});
  @override
  State<TvShell> createState() => _TvShellState();
}

class _TvShellState extends State<TvShell> {
  int _tab = 0;
  static const _tabs = ['Home', 'Search', 'My Space', 'Account'];

  Widget get _page => switch (_tab) {
    0 => const TvHomePage(),
    1 => const TvSearchPage(),
    2 => const TvMyListPage(),
    _ => const TvSignInPage(),
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Column(
          children: [
            FocusTraversalGroup(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(TvSize.safeX, TvSize.safeY, TvSize.safeX, 0),
                child: Row(
                  children: [
                    Image.asset('assets/brand/wordmark_tv.png', height: 44),
                    const SizedBox(width: 64),
                    for (var i = 0; i < _tabs.length; i++)
                      _NavTab(
                        label: _tabs[i],
                        active: i == _tab,
                        onFocus: () {
                          if (_tab != i) setState(() => _tab = i);
                        },
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: KeyedSubtree(key: ValueKey(_tab), child: _page),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTab extends StatefulWidget {
  const _NavTab({required this.label, required this.active, required this.onFocus});
  final String label;
  final bool active;
  final VoidCallback onFocus;

  @override
  State<_NavTab> createState() => _NavTabState();
}

class _NavTabState extends State<_NavTab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final color = _focused ? AppColors.onGold : (widget.active ? AppColors.text : AppColors.textMuted);
    return Focus(
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f) widget.onFocus();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        decoration: BoxDecoration(
          gradient: _focused ? AppColors.goldGradient : null,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.label, style: TvText.nav.copyWith(color: color)),
            if (widget.active && !_focused)
              Container(margin: const EdgeInsets.only(top: 4), width: 28, height: 3, color: AppColors.gold),
          ],
        ),
      ),
    );
  }
}
