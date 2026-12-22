import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/account/support.dart';
import '../../core/app/app_info.dart';
import '../../core/app/app_status.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import '../links.dart';
import '../payments/payment_widgets.dart';
import 'page_screen.dart';
import 'tickets_screen.dart';

/// Help & Support: FAQs with search, support requests, contact details and legal pages.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _query = TextEditingController();
  Timer? _pause;
  List<FaqGroup>? _faqs;
  Object? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _query.addListener(_typed);
    _load();
    appStatus.load(); // contact details may have changed since launch
  }

  @override
  void dispose() {
    _pause?.cancel();
    _query.dispose();
    super.dispose();
  }

  String _last = '';
  void _typed() {
    if (_query.text.trim() == _last) return;
    _last = _query.text.trim();
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 350), _load);
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() => _error = null);
    try {
      final f = await support.faqs(_query.text);
      if (mounted && seq == _seq) setState(() => _faqs = f);
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e);
    }
  }

  void _open(Widget page) => Navigator.of(context).push(SmoothRoute<void>(page));

  @override
  Widget build(BuildContext context) => PaymentScaffold(
    title: 'Help & Support',
    child: ListenableBuilder(
      listenable: appStatus,
      builder: (context, _) {
        final c = appStatus.config.support;
        final others = appStatus.config.pages.where((p) => LegalPage.values.every((l) => l.page?.slug != p.slug));
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            AuthField(controller: _query, label: 'Search for help', textInputAction: TextInputAction.search),
            ..._faqList(),
            const SizedBox(height: 12),
            Text('Contact us', style: AppText.railTitle),
            const SizedBox(height: 8),
            if (session.user != null) ...[
              HelpRow(
                icon: Icons.edit_outlined,
                title: 'Send us a message',
                subtitle: 'Replies arrive in Notifications',
                onTap: () => _open(const NewTicketScreen()),
              ),
              HelpRow(
                icon: Icons.forum_outlined,
                title: 'My support requests',
                onTap: () => _open(const TicketsScreen()),
              ),
            ],
            if (c.email != null)
              HelpRow(
                icon: Icons.email_outlined,
                title: c.email!,
                onTap: () => openOutside(context, Uri(scheme: 'mailto', path: c.email)),
              ),
            if (c.phone != null)
              HelpRow(
                icon: Icons.phone_outlined,
                title: c.phone!,
                onTap: () =>
                    openOutside(context, Uri(scheme: 'tel', path: c.phone!.replaceAll(RegExp(r'[^0-9+]'), ''))),
              ),
            if (c.whatsappUri != null)
              HelpRow(
                icon: Icons.chat_outlined,
                title: 'WhatsApp',
                subtitle: c.whatsapp,
                onTap: () => openOutside(context, c.whatsappUri!),
              ),
            if (c.hours != null) Text('Support hours: ${c.hours}', style: AppText.caption),
            if (LegalPage.values.any((l) => l.exists) || others.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Legal', style: AppText.railTitle),
              const SizedBox(height: 8),
              for (final l in LegalPage.values)
                if (l.exists) HelpRow(icon: Icons.description_outlined, title: l.label, onTap: () => l.open(context)),
              for (final p in others)
                HelpRow(
                  icon: Icons.description_outlined,
                  title: p.title,
                  onTap: () => _open(PageScreen(slug: p.slug, title: p.title)),
                ),
            ],
            const SizedBox(height: 20),
            Text(
              'IMAXX TV ${AppInfo.version}',
              style: AppText.caption.copyWith(color: AppColors.textDim),
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    ),
  );

  List<Widget> _faqList() {
    final f = _faqs;
    if (f == null) {
      return [
        SizedBox(
          height: 140,
          child: LoadingOrError(error: _error, onRetry: _load),
        ),
      ];
    }
    if (_error != null) return [ErrorBanner(friendlyError(_error!))];
    if (f.every((g) => g.items.isEmpty)) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            _last.isEmpty
                ? 'Send us a message and we\'ll help.'
                : 'Nothing found for "$_last". Send us a message instead.',
            style: AppText.body,
          ),
        ),
      ];
    }
    return [
      for (final g in f)
        if (g.items.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Text(g.category, style: AppText.railTitle),
          ),
          for (final q in g.items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
              child: ExpansionTile(
                key: ValueKey('${g.category}/${q.question}'),
                shape: const Border(),
                iconColor: AppColors.gold,
                collapsedIconColor: AppColors.textMuted,
                title: Text(q.question, style: AppText.bodyStrong),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(q.answer, style: AppText.body)],
              ),
            ),
        ],
    ];
  }
}

class HelpRow extends StatelessWidget {
  const HelpRow({super.key, required this.icon, required this.title, this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: AppColors.textMuted),
        title: Text(title, style: AppText.bodyStrong),
        subtitle: subtitle == null ? null : Text(subtitle!, style: AppText.caption),
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
      ),
    ),
  );
}
