import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../core/app/app_status.dart';
import '../../core/payments/models.dart' show shortDate;
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import '../links.dart';
import '../payments/payment_widgets.dart';

/// A content page (`GET /pages/{slug}`): terms, privacy, refunds, about.
class PageScreen extends StatefulWidget {
  const PageScreen({super.key, required this.slug, required this.title});
  final String slug, title;

  @override
  State<PageScreen> createState() => _PageScreenState();
}

class _PageScreenState extends State<PageScreen> {
  ContentPage? _page;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final p = await appStatus.page(widget.slug);
      if (mounted) setState(() => _page = p);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _open(String? href) {
    final uri = Uri.tryParse(href ?? '');
    if (uri == null || !uri.hasScheme) return;
    uri.isScheme('https') || uri.isScheme('http') ? openWeb(context, uri) : openOutside(context, uri);
  }

  @override
  Widget build(BuildContext context) {
    final p = _page;
    return PaymentScaffold(
      title: p == null || p.title.isEmpty ? widget.title : p.title,
      child: p == null
          ? LoadingOrError(error: _error, onRetry: _load)
          : Markdown(
              data: p.updatedAt == null
                  ? p.body
                  : '${p.body}\n\n*Last updated ${shortDate(p.updatedAt!, alwaysYear: true)}*',
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              onTapLink: (_, href, _) => _open(href),
              styleSheet: MarkdownStyleSheet(
                p: AppText.body.copyWith(color: AppColors.text),
                h1: AppText.h1,
                h2: AppText.h2,
                h3: AppText.railTitle,
                a: AppText.bodyStrong.copyWith(color: AppColors.gold),
                listBullet: AppText.body.copyWith(color: AppColors.text),
                strong: AppText.bodyStrong,
                em: AppText.caption,
                blockSpacing: 12,
              ),
            ),
    );
  }
}

/// The legal links the app shows, whatever the admin has filled in: a page published in
/// the admin panel first, else the web address from `/app/config`.
enum LegalPage {
  terms('Terms of Use', 'termsUrl', ['terms', 'terms-of-use', 'terms-and-conditions', 'terms-of-service']),
  privacy('Privacy Policy', 'privacyUrl', ['privacy', 'privacy-policy']),
  refund('Refund Policy', 'refundUrl', ['refund', 'refunds', 'refund-policy']),
  about('About IMAXX TV', 'aboutUrl', ['about', 'about-us']);

  const LegalPage(this.label, this.urlKey, this.slugs);
  final String label, urlKey;
  final List<String> slugs;

  PageRef? get page => appStatus.config.pages.where((p) => slugs.contains(p.slug)).firstOrNull;
  Uri? get url => Uri.tryParse(appStatus.config.legal[urlKey] ?? '');
  bool get exists => page != null || (url?.hasScheme ?? false);

  void open(BuildContext context) {
    final p = page, u = url;
    if (p != null) {
      Navigator.of(context).push(SmoothRoute<void>(PageScreen(slug: p.slug, title: p.title)));
    } else if (u != null && u.hasScheme) {
      openWeb(context, u);
    } else {
      showToast(context, '$label isn\'t published yet.');
    }
  }
}

/// "By creating an account you agree to the **Terms of Use** and **Privacy Policy**."
class LegalLine extends StatelessWidget {
  const LegalLine({super.key, required this.lead});
  final String lead;

  @override
  Widget build(BuildContext context) {
    final style = AppText.caption.copyWith(color: AppColors.textDim);
    Widget link(LegalPage p) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => p.open(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          p.label,
          style: style.copyWith(color: AppColors.text, decoration: TextDecoration.underline),
        ),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('$lead ', style: style, textAlign: TextAlign.center),
        link(LegalPage.terms),
        Text(' and ', style: style),
        link(LegalPage.privacy),
        Text('.', style: style),
      ],
    );
  }
}
