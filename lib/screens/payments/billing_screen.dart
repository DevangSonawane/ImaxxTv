import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/payments/billing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import 'payment_widgets.dart';

/// Payment history (`GET /me/billing`, paged) with GST invoices.
class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  List<BillingEntry>? _items;
  int _page = 0;
  bool _hasMore = true, _loading = false;
  Object? _error;
  String? _downloading;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await billing.api.billing(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _items = [...?_items, ...p.items];
        _page = p.page;
        _hasMore = p.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reload() {
    _page = 0;
    _hasMore = true;
    _items = null;
    return _more();
  }

  /// The PDF needs the sign-in header, so the app downloads it and hands it to the
  /// system sheet (open, save or send).
  Future<void> _invoice(BillingEntry e) async {
    final box = context.findRenderObject() as RenderBox?;
    setState(() => _downloading = e.id);
    try {
      final bytes = await billing.invoice(e);
      final name = '${(e.invoiceNumber ?? 'IMAXX-invoice').replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '-')}.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: name)],
          fileNameOverrides: [name],
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (err) {
      if (mounted) showToast(context, friendlyError(err));
    } finally {
      if (mounted) setState(() => _downloading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return PaymentScaffold(
      title: 'Payments',
      child: items == null
          ? LoadingOrError(error: _error, onRetry: _more)
          : items.isEmpty
          ? Center(child: Text('No payments yet.', style: AppText.body))
          : RefreshIndicator(
              color: AppColors.gold,
              onRefresh: _reload,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                itemCount: items.length + (_hasMore ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i < items.length) return _entry(items[i]);
                  if (_error == null) WidgetsBinding.instance.addPostFrameCallback((_) => _more());
                  return SizedBox(
                    height: 96,
                    child: LoadingOrError(error: _error, onRetry: _more),
                  );
                },
              ),
            ),
    );
  }

  Widget _entry(BillingEntry e) {
    final failed = e.status == 'failed';
    final title = [if (e.item.isNotEmpty) e.item else 'IMAXX TV', ?e.purposeLabel].join(' · ');
    final details = [
      if (e.paidAt != null) shortDate(e.paidAt!, alwaysYear: true),
      if (e.kind == 'rent') 'Rental' else if (e.kind == 'buy') 'Purchase',
      if (e.method != null) e.method!.toUpperCase(),
    ].join(' · ');
    return PaymentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(title, style: AppText.bodyStrong)),
              const SizedBox(width: 12),
              Text(rupees(e.amount), style: AppText.bodyStrong),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text(details, style: AppText.caption)),
              Text(
                e.statusLabel,
                style: AppText.caption.copyWith(
                  color: failed
                      ? AppColors.live
                      : e.status == 'paid'
                      ? AppColors.textMuted
                      : AppColors.gold,
                ),
              ),
            ],
          ),
          if (e.discount > 0 || e.tax > 0)
            Text(
              [if (e.discount > 0) '${rupees(e.discount)} off', if (e.tax > 0) 'GST ${rupees(e.tax)}'].join(' · '),
              style: AppText.caption,
            ),
          if (e.refunded > 0)
            Text('${rupees(e.refunded)} refunded. It reaches you in 5–7 working days.', style: AppText.caption),
          if (failed && e.failureReason != null) Text(e.failureReason!, style: AppText.caption),
          if (e.hasInvoice) ...[
            const Divider(color: AppColors.stroke, height: 20),
            Pressable(
              onTap: _downloading == null ? () => _invoice(e) : null,
              child: Row(
                children: [
                  const Icon(Icons.picture_as_pdf_outlined, size: 18, color: AppColors.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Invoice${e.invoiceNumber == null ? '' : ' ${e.invoiceNumber}'}',
                      style: AppText.chip.copyWith(color: AppColors.gold),
                    ),
                  ),
                  if (_downloading == e.id)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.gold),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
