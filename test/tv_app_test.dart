import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:imaxxtv/ui/tv/screens/tv_details_screen.dart';
import 'package:imaxxtv/ui/tv/tv_app.dart';

/// The big-screen app must be fully usable with a remote: arrows + OK + Back.
void main() {
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const TvApp());
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  testWidgets('home opens with Play focused and remote reaches rails, details and back', (tester) async {
    await boot(tester);
    expect(find.text('Play Trailer'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus, isNotNull);

    // ↓ into the first rail, OK opens details.
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byType(TvDetailsScreen), findsOneWidget);

    // Back returns home.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TvDetailsScreen), findsNothing);
  });

  testWidgets('↑ from the hero reaches the top nav and focusing Search switches page', (tester) async {
    await boot(tester);
    await press(tester, LogicalKeyboardKey.arrowUp); // hero → nav (Home)
    await press(tester, LogicalKeyboardKey.arrowRight); // → Search
    expect(find.text('Search titles, genres, cast'), findsOneWidget);
  });
}
