import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../../core/account/inbox.dart';
import '../../../core/account/support.dart';
import '../../../core/api/api_client.dart';
import '../../../core/app/app_info.dart';
import '../../../core/app/app_status.dart';
import '../../../core/catalogue/catalogue_repository.dart';
import '../../../core/links/app_link.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_page.dart';
import 'tv_details_screen.dart';

/// Help on the big screen: answers, how to reach support, legal pages. Writing to support
/// happens on the phone, where there is a keyboard.
class TvHelpScreen extends StatefulWidget {
  const TvHelpScreen({super.key});

  static Route<void> route() => tvRoute(const TvHelpScreen());

  @override
  State<TvHelpScreen> createState() => _TvHelpScreenState();
}

class _TvHelpScreenState extends State<TvHelpScreen> {
  List<FaqGroup>? _faqs;
  String? _error, _open;

  @override
  void initState() {
    super.initState();
    _load();
    appStatus.load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final f = await support.faqs();
      if (mounted) setState(() => _faqs = f);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _toggle(String q) => setState(() => _open = _open == q ? null : q);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appStatus,
    builder: (context, _) {
      final c = appStatus.config, s = c.support;
      final contact = [
        if (s.email != null) 'Email: ${s.email}',
        if (s.phone != null) 'Phone: ${s.phone}',
        if (s.whatsapp != null) 'WhatsApp: ${s.whatsapp}',
        if (s.hours != null) 'Hours: ${s.hours}',
      ];
      final questions = [for (final g in _faqs ?? const <FaqGroup>[]) ...g.items];
      return TvPage(
        title: 'Help & Support',
        subtitle: [
          ...contact,
          'To write to us, open the IMAXX app on your phone: My Space → Help & Support',
        ].join('\n'),
        children: [
          if (_faqs == null) TvLoading(error: _error, onRetry: _load),
          for (final (i, q) in questions.indexed)
            TvRow(
              title: q.question,
              note: _open == q.question ? q.answer : null,
              autofocus: i == 0,
              onSelect: () => _toggle(q.question),
            ),
          for (final (i, p) in c.pages.indexed)
            TvRow(
              title: p.title,
              autofocus: i == 0 && _faqs != null && questions.isEmpty,
              onSelect: () => Navigator.of(context).push(tvRoute<void>(TvTextPage(page: p))),
            ),
          Text(
            'IMAXX TV ${AppInfo.version}${c.updateAvailable ? ' · version ${c.latestVersion ?? ''} is in the app store' : ''}',
            style: TvText.caption,
          ),
        ],
      );
    },
  );
}

/// Terms, privacy… (`GET /pages/{slug}`). ↑ / ↓ scroll the text.
class TvTextPage extends StatefulWidget {
  const TvTextPage({super.key, required this.page});
  final PageRef page;

  @override
  State<TvTextPage> createState() => _TvTextPageState();
}

class _TvTextPageState extends State<TvTextPage> {
  final _scroll = ScrollController();
  ContentPage? _page;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final p = await appStatus.page(widget.page.slug);
      if (mounted) setState(() => _page = p);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final down = e.logicalKey == LogicalKeyboardKey.arrowDown, up = e.logicalKey == LogicalKeyboardKey.arrowUp;
    if (e is KeyUpEvent || !(down || up) || !_scroll.hasClients) return KeyEventResult.ignored;
    final to = (_scroll.offset + (down ? 400 : -400)).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(to, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final p = _page;
    if (p == null) {
      return TvPage(
        title: widget.page.title,
        children: [TvLoading(error: _error, onRetry: _load)],
      );
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.symmetric(horizontal: 260, vertical: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.title, style: TvText.h1),
              const SizedBox(height: 24),
              MarkdownBody(
                data: p.body,
                styleSheet: MarkdownStyleSheet(
                  p: TvText.body,
                  h1: TvText.h1,
                  h2: TvText.h2,
                  h3: TvText.bodyStrong,
                  listBullet: TvText.body,
                  strong: TvText.bodyStrong,
                  blockSpacing: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The inbox on the big screen. OK marks one read and opens its title; plans, payments
/// and support replies open on the phone.
class TvInboxScreen extends StatefulWidget {
  const TvInboxScreen({super.key});

  static Route<void> route() => tvRoute(const TvInboxScreen());

  @override
  State<TvInboxScreen> createState() => _TvInboxScreenState();
}

class _TvInboxScreenState extends State<TvInboxScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      await inbox.refresh();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _readAll() async {
    try {
      await inbox.markAllRead();
    } on ApiException catch (e) {
      if (mounted) tvNotice(context, e.message);
    }
  }

  Future<void> _open(InboxItem i) async {
    inbox.markRead(i);
    switch (i.link) {
      case TitleLink(:final idOrSlug):
        final nav = Navigator.of(context);
        try {
          final m = await catalogue.resolve(idOrSlug);
          if (mounted) nav.push(TvDetailsScreen.route(m));
        } on ApiException catch (e) {
          if (mounted) tvNotice(context, e.message);
        }
      case null:
        break;
      default:
        tvNotice(context, 'Open the IMAXX app on your phone to continue.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: inbox,
    builder: (context, _) {
      final items = inbox.items;
      return TvPage(
        title: 'Notifications',
        children: [
          if (items == null) TvLoading(error: _error, onRetry: _load),
          if (items != null && items.isEmpty) Text('Nothing new', style: TvText.body),
          for (final (i, n) in (items ?? const <InboxItem>[]).indexed)
            TvRow(title: n.title, note: n.body, highlighted: !n.read, autofocus: i == 0, onSelect: () => _open(n)),
          if (inbox.hasMore) TvRow(title: 'Show more', onSelect: inbox.more),
          if (inbox.unread > 0) TvRow(title: 'Mark all as read', onSelect: _readAll),
        ],
      );
    },
  );
}
