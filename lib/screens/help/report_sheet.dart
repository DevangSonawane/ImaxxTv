import 'package:flutter/material.dart';

import '../../core/account/support.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart';
import 'tickets_screen.dart';

/// "Report a problem" with a title or episode, from the player and the title page.
Future<void> showReportSheet(BuildContext context, {required String titleId, String? episodeId, required String name}) {
  if (session.user == null) {
    showToast(context, 'Sign in to report a problem.');
    return Future.value();
  }
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (_) => _ReportSheet(titleId: titleId, episodeId: episodeId, name: name),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.titleId, this.episodeId, required this.name});
  final String titleId, name;
  final String? episodeId;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _message = TextEditingController();
  ReportReason? _reason;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final r = _reason;
    if (r == null) return setState(() => _error = 'Choose what\'s wrong.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await support.report(widget.titleId, r, episodeId: widget.episodeId, message: _message.text);
      if (!mounted) return;
      showToast(context, 'Thanks, we\'ll look into it.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          children: [
            Text('Report a problem', style: AppText.h1),
            Text(widget.name, style: AppText.body),
            const SizedBox(height: 12),
            if (_error != null) ErrorBanner(_error!),
            for (final r in ReportReason.values)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(r.label, style: AppText.bodyStrong),
                trailing: _reason == r ? const Icon(Icons.check_rounded, color: AppColors.gold) : null,
                onTap: () => setState(() => _reason = r),
              ),
            const SizedBox(height: 8),
            LongField(controller: _message, label: 'Tell us more (optional)', maxLength: 1000, lines: 2),
            AuthButton(label: 'Send report', loading: _busy, onTap: _send),
          ],
        ),
      ),
    ),
  );
}
