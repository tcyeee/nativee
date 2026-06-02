# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## About

**nativee** is a Flutter macOS desktop app for offline-first Chinese↔English translation. By default, inference runs **in-process** via llama.cpp (a `qwen2.5:7b` GGUF model embedded in the app bundle) — no network, no API keys. Users may instead opt into an **online OpenAI-compatible API** (their own Base URL + key + model) via the settings page; only online mode uses the network. Targets **Apple Silicon, macOS 11+**.

> **Status:** Migrating from an earlier Ollama-HTTP design to embedded in-process inference. The abstraction layer, streaming UI, and model-path locator are in place; the concrete inference engine (`FllamaEngine`) and build-time model bundling are being integrated, gated on an `fllama` feasibility spike. See `docs/superpowers/specs/` and `docs/superpowers/plans/` (note: `docs/` is gitignored).

## Commands

```bash
# Run on macOS (Apple Silicon)
flutter run -d macos

# All tests
flutter test

# Single test file
flutter test test/translation/llama_translator_test.dart

# Lint / static analysis
flutter analyze
```

## Architecture

The UI depends only on an abstract `Translator`; the third-party inference library is isolated behind a tiny `LlamaEngine` port, so the engine can be swapped (fllama ↔ custom C wrapper ↔ fake) without touching the UI.

- **`lib/main.dart`** — entry point; `NativeeApp` sets up `MaterialApp` (Catppuccin Mocha dark theme, hardcoded hex), loads `SettingsController`, and mounts `TranslationPage`, injecting a `Translator`.
- **`lib/translation/translator.dart`** — core interfaces: `Translator` (streaming `translate`, `ModelState` via `ValueListenable`, `ensureLoaded`, `cancel`) and `LlamaEngine` (the inference port: `load`/`generate`/`cancel`); plus `ModelState` and `TranslationException`.
- **`lib/translation/llama_translator.dart`** — `LlamaTranslator implements Translator`: orchestrates an injected `LlamaEngine` + prompt builder and manages `ModelState`. Fully testable with fakes.
- **`lib/translation/prompt.dart`** — `buildTranslationPrompt(text, from, to)` pure function (zh↔en).
- **`lib/translation/model_locator.dart`** — `resolveModelPath()` asks the macOS side (MethodChannel `nativee/model`, handled in `macos/Runner/MainFlutterWindow.swift`) for the bundled GGUF's absolute path.
- **`lib/settings/app_settings.dart`** — `AppSettings` + `OnlineConfig` + `TranslationBackend` enum (immutable, value-equal).
- **`lib/settings/settings_store.dart`** — persistence: non-secret fields in `shared_preferences`, API key in Keychain via `flutter_secure_storage` (`SecretStore` port + `KeychainSecretStore`).
- **`lib/settings/settings_controller.dart`** — `ChangeNotifier` holding current `AppSettings`; `load()` / `update()` (in-memory) / `persist()` (write on settings exit).
- **`lib/settings/settings_page.dart`** — full-window settings route: backend segmented control, embedded-model card + "download other models (coming soon)" placeholder, online fields (Base URL / API Key / model) + test-connection.
- **`lib/translation/api_translator.dart`** — `ApiTranslator implements Translator`: OpenAI-compatible `/chat/completions` with SSE streaming; the only code that touches HTTP. Also `testOnlineConnection`.
- **`lib/translation/translator_factory.dart`** — `defaultTranslatorFactory(AppSettings)` selects local (`UnavailableTranslator` placeholder until `FllamaEngine` lands) vs `ApiTranslator` (online).
- **`lib/translation_page.dart`** — the single-page UI. `TranslationPage` is stateful, consumes the `Translator` stream incrementally (debounced 800 ms), and renders model-loading state. Includes a gear icon → settings route, a backend-aware status bar, and rebuilds the translator on settings change. UI split into private widgets: `_LanguageRow`, `_LangDropdown`, `_TextArea`, `_Divider`, `_ResultArea`, `_StatusBar`. Takes an optional `Translator` for test injection.
- **`lib/translation/fllama_engine.dart`** *(pending)* — `FllamaEngine implements LlamaEngine`, the only code that touches `fllama`.

### Key design decisions

- The `Translator`/`LlamaEngine` split isolates the third-party engine, so ~95% of the code is engine-agnostic and unit-testable with `FakeTranslator` / `FakeLlamaEngine`.
- Translation is **streamed**: `translate` returns `Stream<String>`; the UI accumulates chunks. New input or a language swap cancels the in-flight generation.
- The model file (~4.7 GB GGUF) is embedded as a **macOS bundle resource** (a real path, mmap'd — not a Flutter asset) and fetched at build time (kept out of git).
- Fully offline: no network entitlements.
- Language swap copies the current result back to the input and re-triggers translation immediately.
- Input is capped at 2000 characters; the character counter is rendered manually (Flutter's built-in `counterText` is hidden).
- **Backend is swappable at runtime via settings**: `AppSettings.backend` selects local (`UnavailableTranslator` until `FllamaEngine` lands) or online (`ApiTranslator`); the UI only sees `Translator`. Local mode stays fully offline; online mode (user's own OpenAI-compatible endpoint) is the only network path. API keys live in the macOS Keychain, never in prefs or logs.

## Testing

Tests use hand-written fakes — `test/support/fake_translator.dart` for widget tests, and a `FakeLlamaEngine` inside `llama_translator_test.dart`. No network, no real model. Widget tests inject a `FakeTranslator` and drive streaming via `emit` / `finish` / `fail`. The 800 ms debounce is tested by pumping `Duration(milliseconds: 900)`. Real inference is validated manually (needs the model + Apple Silicon + Metal), not in unit CI. Online translator (`ApiTranslator`) uses `MockClient` from `package:http/testing.dart` for all tests — no real network. Settings storage uses `FakeSecretStore` (in-memory) + `SharedPreferences.setMockInitialValues`. All tests are offline.
