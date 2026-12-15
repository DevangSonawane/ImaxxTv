import 'package:flutter/material.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/rails.dart';

class MySpaceScreen extends StatelessWidget {
  const MySpaceScreen({super.key, this.gradient = AppColors.goldGradient});
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ListView(
      padding: EdgeInsets.only(top: top + 12, bottom: 130),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.page),
          child: Row(
            children: [
              Text('My Space', style: AppText.h1),
              const Spacer(),
              const Icon(Icons.cast_rounded),
              const SizedBox(width: 18),
              const Icon(Icons.menu_rounded),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(18)),
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.person_rounded, size: 52, color: AppColors.textMuted),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Profile ABC', style: AppText.h2),
              const Icon(Icons.keyboard_arrow_down_rounded),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text('Premium · 4K + Dolby Atmos', style: AppText.caption.copyWith(color: AppColors.gold)),
        ),
        const SizedBox(height: 20),
        _tile(Icons.notifications_none_rounded, 'Notifications', 'New arrivals & reminders', gradient),
        _tile(Icons.download_rounded, 'Downloads', '3 titles · 2.4 GB', gradient),
        PosterRail(title: 'My List', items: tvSlice(4, 8)),
        PosterRail(title: 'Trailers You\'ve Watched', items: tvSlice(12, 8)),
        const SizedBox(height: 12),
        _tile(Icons.workspace_premium_outlined, 'Subscription', 'Manage your plan', gradient),
        _tile(Icons.settings_outlined, 'App Settings', 'Playback, downloads, language', gradient),
        _tile(Icons.help_outline_rounded, 'Help & Support', '', gradient),
      ],
    );
  }

  Widget _tile(IconData icon, String title, String sub, Gradient g) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 5),
    child: Pressable(
      scale: 0.98,
      onTap: () {},
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.stroke),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(gradient: g, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: AppColors.onGold, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.bodyStrong),
                  if (sub.isNotEmpty) Text(sub, style: AppText.caption),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    ),
  );
}
