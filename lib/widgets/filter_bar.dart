import 'package:flutter/material.dart';

import '../core/catalogue/catalogue_repository.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Type / genre / language / year chips for `/browse` and `/search`.
/// Genres and languages come from `/genres` and `/languages?type=content`.
class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.filter, required this.onChanged, this.showType = true});
  final BrowseFilter filter;
  final ValueChanged<BrowseFilter> onChanged;
  final bool showType;

  Future<T?> _pick<T>(BuildContext context, String title, List<(T?, String)> options, T? current) {
    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.6),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(Gap.page),
                child: Text(title, style: AppText.h2),
              ),
              for (final (value, label) in options)
                ListTile(
                  title: Text(label, style: value == current ? AppText.h2 : AppText.bodyStrong),
                  // null = "Any": pop a sentinel the caller turns into "clear".
                  onTap: () => Navigator.pop(sheet, value ?? _any),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static const _any = #any;

  Future<void> _genre(BuildContext context) async {
    final list = await catalogue.genres().catchError((_) => const <NamedRef>[]);
    if (!context.mounted) return;
    final v = await _pick<Object>(context, 'Genre', [
      (null, 'Any genre'),
      for (final g in list) (g.slug, g.name),
    ], filter.genre);
    if (v == null) return;
    onChanged(v == _any ? filter.copyWith(clear: {'genre'}) : filter.copyWith(genre: v as String));
  }

  Future<void> _language(BuildContext context) async {
    final list = await catalogue.languages().catchError((_) => const <LanguageRef>[]);
    if (!context.mounted) return;
    final v = await _pick<Object>(context, 'Language', [
      (null, 'Any language'),
      for (final l in list)
        (l.code, l.nativeName == null || l.nativeName == l.name ? l.name : '${l.name} · ${l.nativeName}'),
    ], filter.language);
    if (v == null) return;
    onChanged(v == _any ? filter.copyWith(clear: {'language'}) : filter.copyWith(language: v as String));
  }

  Future<void> _year(BuildContext context) async {
    final now = DateTime.now().year;
    final v = await _pick<Object>(context, 'Release year', [
      (null, 'Any year'),
      for (var y = now; y >= now - 40; y--) (y, '$y'),
    ], filter.year);
    if (v == null) return;
    onChanged(v == _any ? filter.copyWith(clear: {'year'}) : filter.copyWith(year: v as int));
  }

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[
      if (showType) ...[
        PillChip(
          label: 'Movies',
          selected: filter.type == TitleType.movie,
          onTap: () => onChanged(
            filter.type == TitleType.movie ? filter.copyWith(clear: {'type'}) : filter.copyWith(type: TitleType.movie),
          ),
        ),
        PillChip(
          label: 'Series',
          selected: filter.type == TitleType.series,
          onTap: () => onChanged(
            filter.type == TitleType.series
                ? filter.copyWith(clear: {'type'})
                : filter.copyWith(type: TitleType.series),
          ),
        ),
      ],
      PillChip(
        label: filter.genre == null ? 'Genre' : _label(filter.genre!),
        dropdown: true,
        selected: filter.genre != null,
        onTap: () => _genre(context),
      ),
      PillChip(
        label: filter.language == null ? 'Language' : filter.language!.toUpperCase(),
        dropdown: true,
        selected: filter.language != null,
        onTap: () => _language(context),
      ),
      PillChip(
        label: filter.year == null ? 'Year' : '${filter.year}',
        dropdown: true,
        selected: filter.year != null,
        onTap: () => _year(context),
      ),
    ];
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 8),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: Gap.s),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }

  static String _label(String slug) =>
      slug.split('-').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
}
