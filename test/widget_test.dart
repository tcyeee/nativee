import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/main.dart';
import 'package:nativee/settings/settings_controller.dart';
import 'package:nativee/settings/settings_store.dart';
import 'support/fake_secret_store.dart';

void main() {
  testWidgets('NativeeApp smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsController(SettingsStore(prefs, FakeSecretStore()));
    await tester.pumpWidget(NativeeApp(settings: settings));
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
