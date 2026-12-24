import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/widgets/android_app_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Bandeau Android : visible, puis masqué après fermeture', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AndroidAppBanner(force: true))),
    );
    await tester.pumpAndSettle();
    expect(find.text("Installez l'application Android"), findsOneWidget);
    expect(find.text('Télécharger'), findsOneWidget);

    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text("Installez l'application Android"), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AndroidAppBanner(key: ValueKey(2), force: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Installez l'application Android"), findsNothing);
  });

  testWidgets('Hors Android web, le bandeau ne s\'affiche pas', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AndroidAppBanner())),
    );
    await tester.pumpAndSettle();
    expect(find.text("Installez l'application Android"), findsNothing);
  });
}
