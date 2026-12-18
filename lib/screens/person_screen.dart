import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import '../widgets/rails.dart';

void openPerson(BuildContext context, String personId, {String? name}) =>
    Navigator.of(context).push(SmoothRoute(PersonScreen(personId: personId, name: name)));

/// Actor / crew page (`GET /people/{id}`): photo, bio and their titles, newest first.
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.personId, this.name});
  final String personId;
  final String? name;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  late Future<PersonView> _future = catalogue.person(widget.personId);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: FutureBuilder<PersonView>(
        future: _future,
        builder: (context, snap) {
          final v = snap.data;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(4, top + 4, Gap.page, 8),
                  child: Row(
                    children: [
                      IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
                      Expanded(child: Text(v?.person.name ?? widget.name ?? '', style: AppText.h1)),
                    ],
                  ),
                ),
              ),
              if (snap.hasError)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          snap.error is ApiException ? (snap.error as ApiException).message : 'Something went wrong',
                        ),
                        TextButton(
                          onPressed: () => setState(() => _future = catalogue.person(widget.personId)),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (v == null)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator(color: AppColors.gold)),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipOval(
                          child: SizedBox(
                            width: 96,
                            height: 96,
                            child: v.person.photoUrl == null
                                ? const ColoredBox(
                                    color: AppColors.surfaceHigh,
                                    child: Icon(Icons.person_rounded, size: 56, color: AppColors.textMuted),
                                  )
                                : ArtImage(v.person.photoUrl!),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(child: Text(v.person.bio ?? '', style: AppText.body)),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.all(Gap.page),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.7,
                    ),
                    itemCount: v.titles.length,
                    itemBuilder: (_, i) => PosterCard(media: v.titles[i]),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
