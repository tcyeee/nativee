import 'package:flutter/material.dart';
import 'translation_page.dart';

void main() {
  runApp(const NativeeApp());
}

class NativeeApp extends StatelessWidget {
  const NativeeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nativee',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF1e1e2e),
        colorScheme: const ColorScheme.dark(
          surface: Color(0xFF181825),
          primary: Color(0xFF89b4fa),
        ),
      ),
      home: const TranslationPage(),
    );
  }
}
