import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:better_express/ollama_client.dart';
import 'package:better_express/translation_page.dart';

class MockOllamaClient extends Mock implements OllamaClient {}

void main() {
  late MockOllamaClient mockClient;

  setUp(() {
    mockClient = MockOllamaClient();
    when(() => mockClient.isConnected()).thenAnswer((_) async => true);
  });

  Widget buildPage() => MaterialApp(
        home: TranslationPage(client: mockClient),
      );

  testWidgets('renders language dropdowns and swap button', (tester) async {
    await tester.pumpWidget(buildPage());
    await tester.pump();

    expect(find.text('🇨🇳 中文'), findsOneWidget);
    expect(find.text('🇺🇸 English'), findsOneWidget);
    expect(find.byIcon(Icons.swap_horiz), findsOneWidget);
  });

  testWidgets('shows connected status indicator', (tester) async {
    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();

    expect(find.textContaining('已连接'), findsOneWidget);
  });

  testWidgets('swap button exchanges source and target language', (tester) async {
    when(() => mockClient.translate(any(), any(), any()))
        .thenAnswer((_) async => '');
    await tester.pumpWidget(buildPage());
    await tester.pump();

    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pump();

    final dropdowns = tester
        .widgetList<DropdownButton<String>>(
            find.byType(DropdownButton<String>))
        .toList();
    expect(dropdowns[0].value, 'en');
    expect(dropdowns[1].value, 'zh');
  });

  testWidgets('shows translation result after 800ms debounce', (tester) async {
    when(() => mockClient.translate('你好', 'zh', 'en'))
        .thenAnswer((_) async => 'Hello');

    await tester.pumpWidget(buildPage());
    await tester.pump();

    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();

    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('shows error message when translation throws OllamaException',
      (tester) async {
    when(() => mockClient.translate(any(), any(), any()))
        .thenThrow(OllamaException('ollama 未连接，请先运行 ollama serve'));

    await tester.pumpWidget(buildPage());
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'test');
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();

    expect(find.textContaining('未连接'), findsWidgets);
  });

  testWidgets('clears result when input is cleared', (tester) async {
    when(() => mockClient.translate('你好', 'zh', 'en'))
        .thenAnswer((_) async => 'Hello');

    await tester.pumpWidget(buildPage());
    await tester.pump();

    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    expect(find.text('Hello'), findsNothing);
  });
}
