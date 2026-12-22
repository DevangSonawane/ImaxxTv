import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../theme/app_theme.dart';
import 'auth/auth_widgets.dart';

/// `409 SCREEN_LIMIT_REACHED`: lists where the account is playing now and stops one of
/// them. True when a screen was freed and the video can be tried again.
Future<bool> showScreenLimit(BuildContext context, ApiException error) async =>
    await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => _ScreenLimitSheet(error: error),
    ) ??
    false;

class _ScreenLimitSheet extends StatefulWidget {
  const _ScreenLimitSheet({required this.error});
  final ApiException error;

  @override
  State<_ScreenLimitSheet> createState() => _ScreenLimitSheetState();
}

class _ScreenLimitSheetState extends State<_ScreenLimitSheet> {
  late final _devices = ActiveDevice.listFrom(widget.error.details);
  String? _stopping, _error;

  Future<void> _stop(ActiveDevice d) async {
    if (_stopping != null) return;
    setState(() {
      _stopping = d.deviceId;
      _error = null;
    });
    try {
      await catalogue.api.releaseDevice(d.deviceId);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = friendlyError(e);
          _stopping = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Too many screens', style: AppText.h1),
          const SizedBox(height: 6),
          Text(
            'Your plan\'s screens are all in use. Stop one to watch here, or change your plan for more.',
            style: AppText.body,
          ),
          const SizedBox(height: 10),
          if (_error != null) ErrorBanner(_error!),
          for (final d in _devices)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.devices_rounded, color: AppColors.textMuted),
              title: Text(d.name, style: AppText.bodyStrong),
              subtitle: d.watching == null ? null : Text(d.watching!, style: AppText.caption),
              trailing: TextButton(
                onPressed: _stopping == null ? () => _stop(d) : null,
                child: Text(_stopping == d.deviceId ? 'Stopping…' : 'Stop'),
              ),
            ),
          const SizedBox(height: 6),
          AuthButton(label: 'Try again', onTap: () => Navigator.of(context).pop(true)),
          LinkText('Not now', onTap: () => Navigator.of(context).pop(false), color: AppColors.textMuted),
        ],
      ),
    ),
  );
}
