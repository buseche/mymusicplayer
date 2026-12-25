import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/screens/info_screen.dart';

void main() {
  late List<Uri> opened;

  Future<void> pumpInfo(
    WidgetTester tester,
    Locale locale, {
    bool opens = true,
  }) async {
    opened = [];
    tester.platformDispatcher.localeTestValue = locale;
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: InfoScreen(
          openLink: (uri) async {
            opened.add(uri);
            return opens;
          },
        ),
      ),
    );
  }

  testWidgets('shows Spanish when the device is in Spanish', (tester) async {
    await pumpInfo(tester, const Locale('es', 'VE'));

    expect(find.textContaining('cancelara mi suscripción'), findsOneWidget);
    expect(find.text('Donar'), findsOneWidget);
  });

  testWidgets('falls back to English for any other language', (tester) async {
    await pumpInfo(tester, const Locale('fr', 'FR'));

    expect(find.textContaining('canceled my subscription'), findsOneWidget);
    expect(find.textContaining('DeepL'), findsNothing);
    expect(find.text('Donate'), findsOneWidget);
  });

  testWidgets('opens the donation and website links', (tester) async {
    await pumpInfo(tester, const Locale('es'));

    for (final label in ['Donar', 'Star en GitHub', 'www.bucketcode.net']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }

    expect(opened.map((uri) => '$uri'), [
      'https://paypal.me/BryanUseche',
      'https://github.com/buseche/mymusicplayer',
      'https://www.bucketcode.net',
    ]);
  });

  testWidgets('says so when a link cannot be opened', (tester) async {
    await pumpInfo(tester, const Locale('en'), opens: false);

    await tester.tap(find.text('Donate'));
    await tester.pump();

    expect(find.textContaining('Could not open'), findsOneWidget);
  });
}
