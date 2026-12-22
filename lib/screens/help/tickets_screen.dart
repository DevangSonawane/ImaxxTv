import 'package:flutter/material.dart';

import '../../core/account/support.dart';
import '../../core/payments/billing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../auth/auth_widgets.dart';
import '../payments/payment_widgets.dart';

/// My support requests (`GET /support/tickets`), all / open / closed, paged.
class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key});

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  bool? _open;
  List<Ticket>? _items;
  Object? _error;
  int _page = 0, _seq = 0;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  Future<void> _load(int page) async {
    final seq = ++_seq;
    setState(() => _error = null);
    try {
      final p = await support.tickets(open: _open, page: page);
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = [if (page > 1) ...?_items, ...p.items];
        _page = page;
        _hasMore = p.hasMore;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e);
    }
  }

  void _filter(bool? open) {
    setState(() {
      _open = open;
      _items = null;
    });
    _load(1);
  }

  Future<void> _show(Widget page) async {
    await Navigator.of(context).push(SmoothRoute<void>(page));
    if (mounted) _load(1);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return PaymentScaffold(
      title: 'Support requests',
      bottom: AuthButton(label: 'New request', onTap: () => _show(const NewTicketScreen())),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                for (final (label, value) in const [('All', null), ('Open', true), ('Closed', false)])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PillChip(label: label, selected: _open == value, onTap: () => _filter(value)),
                  ),
              ],
            ),
          ),
          Expanded(
            child: items == null
                ? LoadingOrError(error: _error, onRetry: () => _load(1))
                : items.isEmpty
                ? Center(child: Text('No requests here.', style: AppText.body))
                : RefreshIndicator(
                    color: AppColors.gold,
                    onRefresh: () => _load(1),
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: items.length + (_hasMore ? 1 : 0),
                      itemBuilder: (_, i) => i < items.length
                          ? _row(items[i])
                          : TextButton(onPressed: () => _load(_page + 1), child: const Text('Show more')),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _row(Ticket t) => PaymentCard(
    highlighted: t.status == 'waiting_on_user',
    child: Pressable(
      onTap: () => _show(TicketScreen(id: t.id, subject: t.subject)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.subject, style: AppText.bodyStrong),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    '#${t.number}',
                    t.category.label,
                    if (t.lastMessageAt != null) shortDate(t.lastMessageAt!),
                  ].join(' · '),
                  style: AppText.caption,
                ),
              ),
              Text(
                t.statusLabel,
                style: AppText.caption.copyWith(color: t.isClosed ? AppColors.textMuted : AppColors.gold),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// One request with its conversation; reply or close it.
class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.id, this.subject});
  final String id;
  final String? subject;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  final _reply = TextEditingController();
  Ticket? _ticket;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final t = await support.ticket(widget.id);
      if (mounted) setState(() => _ticket = t);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<Ticket> Function() call, {VoidCallback? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final t = await call();
      if (!mounted) return;
      setState(() => _ticket = t);
      done?.call();
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _send() {
    if (_reply.text.trim().isEmpty) return;
    _run(() => support.reply(widget.id, _reply.text), done: _reply.clear);
  }

  void _close() => _run(() => support.close(widget.id), done: () => showToast(context, 'Request closed'));

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(t == null ? 'Support request' : 'Request #${t.number}', style: AppText.h2),
        actions: [
          if (t != null && !t.isClosed)
            TextButton(
              onPressed: _busy ? null : _close,
              child: Text('Close', style: AppText.chip.copyWith(color: AppColors.gold)),
            ),
        ],
      ),
      body: t == null
          ? LoadingOrError(error: _error, onRetry: _load)
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    color: AppColors.gold,
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        Text(t.subject, style: AppText.h1),
                        const SizedBox(height: 4),
                        Text('${t.category.label} · ${t.statusLabel}', style: AppText.caption),
                        const SizedBox(height: 16),
                        for (final m in t.messages) _message(m),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: t.isClosed
                        ? Text('This request is closed. Start a new one if you need more help.', style: AppText.caption)
                        : Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _reply,
                                  minLines: 1,
                                  maxLines: 5,
                                  maxLength: 5000,
                                  style: AppText.bodyStrong,
                                  decoration: InputDecoration(
                                    hintText: 'Write a reply',
                                    hintStyle: AppText.body,
                                    counterText: '',
                                    filled: true,
                                    fillColor: AppColors.surface,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Send',
                                onPressed: _busy ? null : _send,
                                icon: const Icon(Icons.send_rounded, color: AppColors.gold),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _message(TicketMessage m) {
    if (m.author == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(m.body, style: AppText.caption, textAlign: TextAlign.center),
      );
    }
    final mine = m.author == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: mine ? AppColors.surfaceHigh : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: mine ? AppColors.stroke : AppColors.goldDeep.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                mine ? 'You' : (m.staffName ?? 'IMAXX TV support'),
                if (m.createdAt != null) shortDate(m.createdAt!),
              ].join(' · '),
              style: AppText.caption,
            ),
            const SizedBox(height: 4),
            Text(m.body, style: AppText.body.copyWith(color: AppColors.text)),
          ],
        ),
      ),
    );
  }
}

/// Contact support. A payment problem can point at the payment it is about.
class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key, this.titleId, this.titleName});

  /// Set when it starts from a title.
  final String? titleId, titleName;

  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  final _subject = TextEditingController(), _message = TextEditingController();
  late TicketCategory _category = widget.titleId == null ? TicketCategory.account : TicketCategory.playback;
  List<BillingEntry> _payments = const [];
  BillingEntry? _payment;
  bool _busy = false;
  String? _error, _subjectError, _messageError;

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  void _pick(TicketCategory c) {
    setState(() => _category = c);
    if (c == TicketCategory.payment && _payments.isEmpty) _loadPayments();
  }

  Future<void> _loadPayments() async {
    try {
      final p = await billing.api.billing(limit: 10);
      if (mounted) setState(() => _payments = p.items);
    } catch (_) {
      // The request works without it.
    }
  }

  Future<void> _send() async {
    setState(() {
      _subjectError = _subject.text.trim().isEmpty ? 'Say in a few words what it\'s about.' : null;
      _messageError = _message.text.trim().isEmpty ? 'Tell us what happened.' : null;
      _error = null;
    });
    if (_subjectError != null || _messageError != null) return;
    setState(() => _busy = true);
    try {
      final t = await support.create(
        category: _category,
        subject: _subject.text,
        message: _message.text,
        titleId: widget.titleId,
        paymentId: _category == TicketCategory.payment ? _payment?.id : null,
      );
      if (!mounted) return;
      showToast(context, 'Sent. We\'ll reply in Notifications.');
      Navigator.of(context).pushReplacement(SmoothRoute<void>(TicketScreen(id: t.id, subject: t.subject)));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PaymentScaffold(
    title: 'New request',
    bottom: AuthButton(label: 'Send', loading: _busy, onTap: _send),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (_error != null) ErrorBanner(_error!),
        if (widget.titleName != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('About ${widget.titleName}', style: AppText.bodyStrong),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in TicketCategory.values)
              PillChip(label: c.label, selected: c == _category, onTap: () => _pick(c)),
          ],
        ),
        const SizedBox(height: 16),
        if (_category == TicketCategory.payment && _payments.isNotEmpty) ...[
          Text('Which payment? (optional)', style: AppText.caption),
          const SizedBox(height: 8),
          for (final p in _payments)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                _payment == p ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: _payment == p ? AppColors.gold : AppColors.textMuted,
              ),
              title: Text('${p.item} · ${rupees(p.amount)}', style: AppText.bodyStrong),
              subtitle: Text(
                [p.statusLabel, if (p.createdAt != null) shortDate(p.createdAt!, alwaysYear: true)].join(' · '),
                style: AppText.caption,
              ),
              onTap: () => setState(() => _payment = _payment == p ? null : p),
            ),
          const SizedBox(height: 8),
        ],
        LongField(controller: _subject, label: 'Subject', maxLength: 150, lines: 1, errorText: _subjectError),
        LongField(controller: _message, label: 'What happened?', maxLength: 5000, lines: 6, errorText: _messageError),
        Text('Your device and app version are sent along.', style: AppText.caption),
      ],
    ),
  );
}

/// A text box with a length limit, for messages and reviews.
class LongField extends StatelessWidget {
  const LongField({
    super.key,
    required this.controller,
    required this.label,
    required this.maxLength,
    this.lines = 4,
    this.errorText,
  });
  final TextEditingController controller;
  final String label;
  final int maxLength, lines;
  final String? errorText;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      maxLength: maxLength,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 4,
      textCapitalization: TextCapitalization.sentences,
      style: AppText.bodyStrong.copyWith(fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AppText.body,
        alignLabelWithHint: true,
        errorText: errorText,
        counterStyle: AppText.caption.copyWith(color: AppColors.textDim),
        filled: true,
        fillColor: const Color(0xFF2A2A2E),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
      ),
    ),
  );
}
