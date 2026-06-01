import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/main.dart';

void main() {
  testWidgets('NativeeApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const NativeeApp());
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
