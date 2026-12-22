import 'package:flutter/material.dart';

import '../../core/app/app_status.dart';
import '../../theme/app_theme.dart';
import 'tv_theme.dart';
import 'widgets/tv_focusable.dart';

/// Covers the big-screen app during maintenance, or when this version is too old.
class TvStatusGate extends StatelessWidget {
  const TvStatusGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appStatus,
    builder: (context, _) {
      final message = appStatus.maintenance;
      final covered = message != null || appStatus.mustUpdate;
      return Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(excluding: covered, child: child),
          if (covered)
            FocusScope(
              autofocus: true,
              child: Material(
                color: AppColors.bg,
                child: Padding(
                  padding: const EdgeInsets.all(TvSize.safeX),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset('assets/brand/wordmark_tv.png', height: 60),
                      const SizedBox(height: 60),
                      Text(message != null ? 'We\'ll be back soon' : 'Update IMAXX TV', style: TvText.display),
                      const SizedBox(height: 20),
                      Text(
                        message ?? 'This version no longer works. Open the app store on this TV and update IMAXX TV to keep watching.',
                        style: TvText.body.copyWith(fontSize: 28),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 48),
                      TvButton(label: 'Try again', autofocus: true, onSelect: appStatus.retry),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
