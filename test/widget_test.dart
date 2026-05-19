import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:better_express/main.dart';

void main() {
  testWidgets('BetterExpressApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const BetterExpressApp());
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
