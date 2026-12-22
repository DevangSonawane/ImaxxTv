import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import 'tv_focusable.dart';

Route<T> tvRoute<T>(Widget page) => PageRouteBuilder<T>(
  pageBuilder: (_, _, _) => page,
  transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
);

void tvNotice(BuildContext context, String text) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text, style: TvText.bodyStrong)));

/// A big-screen page with a heading and a scrolling list the remote moves through.
class TvPage extends StatelessWidget {
  const TvPage({super.key, required this.title, this.subtitle, required this.children});
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: ListView(
      padding: const EdgeInsets.fromLTRB(TvSize.safeX, 60, TvSize.safeX, TvSize.safeY * 2),
      children: [
        Text(title, style: TvText.h1),
        if (subtitle != null) ...[const SizedBox(height: 8), Text(subtitle!, style: TvText.body)],
        const SizedBox(height: 32),
        ...children,
      ],
    ),
  );
}

/// A focusable line: title, optional note and value. OK runs [onSelect].
class TvRow extends StatelessWidget {
  const TvRow({
    super.key,
    required this.title,
    this.note,
    this.value,
    required this.onSelect,
    this.autofocus = false,
    this.highlighted = false,
  });
  final String title;
  final String? note, value;
  final VoidCallback onSelect;
  final bool autofocus, highlighted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Align(
      alignment: Alignment.centerLeft,
      child: TvFocusable(
        autofocus: autofocus,
        scale: 1.02,
        onSelect: onSelect,
        child: Container(
          width: 1200,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
          color: AppColors.surface,
          child: Row(
            children: [
              if (highlighted) ...[
                const Icon(Icons.circle, size: 14, color: AppColors.gold),
                const SizedBox(width: 18),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TvText.bodyStrong),
                    if (note != null && note!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(note!, style: TvText.caption),
                    ],
                  ],
                ),
              ),
              if (value != null) Text(value!, style: TvText.bodyStrong.copyWith(color: AppColors.gold)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Loading, or the error with Try again.
class TvLoading extends StatelessWidget {
  const TvLoading({super.key, this.error, required this.onRetry});
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => error == null
      ? const Padding(
          padding: EdgeInsets.all(80),
          child: Center(child: CircularProgressIndicator(color: AppColors.gold)),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(error!, style: TvText.body),
            const SizedBox(height: 24),
            TvButton(label: 'Try again', autofocus: true, onSelect: onRetry),
          ],
        );
}
