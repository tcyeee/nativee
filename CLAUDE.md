# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## About

**better_express** is a Flutter macOS desktop app for Chinese↔English translation powered by a local [Ollama](https://ollama.com) instance running `qwen2.5:7b`. It requires no internet connection or API keys — all inference runs locally.

## Commands

```bash
# Run on macOS
flutter run -d macos

# All tests
flutter test

# Single test file
flutter test test/ollama_client_test.dart

# Lint / static analysis
flutter analyze
```

## Architecture

The app has three files in `lib/`:

- **`main.dart`** — entry point; sets up `MaterialApp` with the Catppuccin Mocha dark theme (hardcoded hex colors) and mounts `TranslationPage`.
- **`ollama_client.dart`** — HTTP client wrapping the Ollama REST API (`/api/tags` for health, `/api/generate` for translation). Accepts an injected `http.Client` for testability. Throws `OllamaException` for all error cases (timeout, 404 model not found, connection refused).
- **`translation_page.dart`** — the single-page UI. `TranslationPage` is stateful and owns debounced translation (800 ms). UI is split into private widget classes: `_LanguageRow`, `_LangDropdown`, `_TextArea`, `_Divider`, `_ResultArea`, `_StatusBar`. Accepts an optional `OllamaClient` constructor parameter for test injection.

### Key design decisions

- `OllamaClient` is injected into `TranslationPage` so widget tests can pass a `MockOllamaClient` (via `mocktail`) without hitting the network.
- The divider between input and result shows the model name (`qwen2.5:7b`) at rest and a spinner while translating. This label is hardcoded in `_Divider`.
- Language swap copies current `_result` back to input and re-triggers translation immediately (no debounce).
- Input is capped at 2000 characters; the character counter is rendered manually (Flutter's built-in `counterText` is hidden).

## Testing

Tests use `mocktail` for mocking. `OllamaClient` tests mock `http.Client` directly; widget tests mock `OllamaClient`. The 800 ms debounce is tested by pumping `Duration(milliseconds: 900)`.
