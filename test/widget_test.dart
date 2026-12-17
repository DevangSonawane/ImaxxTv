import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:imaxxtv/main.dart';

void main() {
  testWidgets('App boots into IMAXX TV home', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(const ImaxxApp(restoreSession: false));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 3)); // past the splash
    expect(find.bySemanticsLabel('IMAXX TV'), findsOneWidget);
    expect(find.bySemanticsLabel('IMAXX MINI'), findsOneWidget);
  });
}
