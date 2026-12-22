import 'package:flutter/material.dart';

import '../../core/app/app_status.dart';
import '../../core/payments/models.dart' show shortDate;
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart';
import '../links.dart';

/// Sits above every phone screen: covers the app during maintenance or when this version
/// is too old, and offers an optional update once per launch.
class StartupGate extends StatelessWidget {
  const StartupGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appStatus,
    builder: (context, _) {
      final message = appStatus.maintenance;
      final cover = message != null
          ? MaintenanceView(message: message)
          : appStatus.mustUpdate
          ? const UpdateView()
          : null;
      return Stack(
        children: [
          // Kept alive underneath, so coming back doesn't lose the viewer's place.
          TickerMode(
            enabled: cover == null,
            child: ExcludeFocus(excluding: cover != null, child: child),
          ),
          if (cover != null)
            Positioned.fill(child: cover)
          else if (appStatus.offerUpdate)
            const Align(alignment: Alignment.bottomCenter, child: _UpdateOffer()),
        ],
      );
    },
  );
}

/// The time in "Back around 14:30" / "Back around 14:30, 24 Dec".
String? maintenanceEnd(DateTime? at) {
  if (at == null || at.isBefore(DateTime.now())) return null;
  final now = DateTime.now();
  final time = '${at.hour}:${at.minute.toString().padLeft(2, '0')}';
  final today = at.year == now.year && at.month == now.month && at.day == now.day;
  return 'Back around $time${today ? '' : ', ${shortDate(at)}'}';
}

class _Cover extends StatelessWidget {
  const _Cover({required this.icon, required this.title, required this.message, required this.button});
  final IconData icon;
  final String title, message;
  final Widget button;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black,
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Image.asset('assets/brand/wordmark_tv.png', height: 26),
            const SizedBox(height: 48),
            Icon(icon, size: 64, color: AppColors.gold),
            const SizedBox(height: 24),
            Text(title, style: AppText.display, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(message, style: AppText.body.copyWith(fontSize: 15), textAlign: TextAlign.center),
            const SizedBox(height: 32),
            button,
          ],
        ),
      ),
    ),
  );
}

class MaintenanceView extends StatefulWidget {
  const MaintenanceView({super.key, required this.message});
  final String message;

  @override
  State<MaintenanceView> createState() => _MaintenanceViewState();
}

class _MaintenanceViewState extends State<MaintenanceView> {
  bool _checking = false;

  Future<void> _retry() async {
    setState(() => _checking = true);
    await appStatus.retry();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final end = maintenanceEnd(appStatus.config.maintenanceEndsAt);
    return _Cover(
      icon: Icons.construction_rounded,
      title: 'We\'ll be back soon',
      message: [widget.message, ?end].join('\n\n'),
      button: AuthButton(label: 'Try again', loading: _checking, onTap: _retry),
    );
  }
}

/// "Update the app": nothing else works until then.
class UpdateView extends StatelessWidget {
  const UpdateView({super.key});

  @override
  Widget build(BuildContext context) {
    final url = Uri.tryParse(appStatus.config.storeUrl ?? '');
    return _Cover(
      icon: Icons.system_update_rounded,
      title: 'Update IMAXX TV',
      message: 'This version no longer works. Get the latest one to keep watching.',
      button: url == null || !url.hasScheme
          ? Text('Open your app store to update.', style: AppText.bodyStrong, textAlign: TextAlign.center)
          : AuthButton(label: 'Update now', onTap: () => openOutside(context, url)),
    );
  }
}

class _UpdateOffer extends StatelessWidget {
  const _UpdateOffer();

  @override
  Widget build(BuildContext context) {
    final url = Uri.tryParse(appStatus.config.storeUrl ?? '');
    final version = appStatus.config.latestVersion;
    return SafeArea(
      minimum: const EdgeInsets.all(16),
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Update available', style: AppText.h2),
              Text('IMAXX TV ${version ?? ''} is ready to install.'.replaceAll('  ', ' '), style: AppText.body),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: appStatus.dismissUpdate, child: const Text('Later')),
                  if (url != null && url.hasScheme)
                    TextButton(
                      onPressed: () {
                        appStatus.dismissUpdate();
                        openOutside(context, url);
                      },
                      child: const Text('Update'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
