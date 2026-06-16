# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## About

**nativee** is a Flutter macOS desktop app for Chinese↔English translation. Translation runs against an **online OpenAI-compatible API** — the user supplies their own provider (DeepSeek / OpenAI presets, or a fully custom Base URL), API key, and model via the settings page. Input language is auto-detected (zh→en; English input gets IELTS-optimization suggestions). Targets **Apple Silicon, macOS 11+**.

> The app was previously offline-first (embedded `qwen2.5:7b` GGUF via llama.cpp). Local in-process inference has been removed; the app is now online-only. The `Translator` abstraction is retained so the network path stays isolated and testable.

## Commands

```bash
# Run on macOS (Apple Silicon)
flutter run -d macos

# All tests
flutter test

# Single test file
flutter test test/translation/api_translator_test.dart

# Lint / static analysis
flutter analyze

# Release build (.app)
flutter build macos --release

# Build + install/overwrite into /Applications (run after each feature update;
# the user launches the installed copy, so build/ alone won't update it)
./scripts/install.sh          # add --open to also launch it
```

## Architecture

The UI depends only on an abstract `Translator`; the HTTP layer is isolated behind the single `ApiTranslator` implementation, so the UI is engine-agnostic and unit-testable with a `FakeTranslator`.

- **`lib/main.dart`** — entry point; `NativeeApp` (stateful) sets up `MaterialApp` with light/dark Catppuccin themes (`buildLightTheme`/`buildDarkTheme`) and `themeMode` from settings, mounts `TranslationPage`. It also keeps the macOS titlebar in sync with the active theme (see `window/window_chrome.dart`): on settings change and `didChangePlatformBrightness`, it pushes the effective brightness to native.
- **`lib/theme/app_theme.dart`** — `AppColors` (`ThemeExtension`) holds the semantic palette (Mocha dark / Latte light); all UI colors come from `AppColors.of(context)` so they track the theme.
- **`lib/window/window_chrome.dart`** — `WindowChrome.setBrightness(Brightness)` over MethodChannel `nativee/window`; tells the macOS side to recolor the transparent titlebar / window background. No-op off macOS or in tests.
- **`lib/translation/translator.dart`** — core interface: `Translator` (streaming `translate`, `ModelState` via `ValueListenable`, `ensureLoaded`, `cancel`, `dispose`); plus `ModelState` and `TranslationException`.
- **`lib/translation/prompt.dart`** — `buildTranslationPrompt(...)` pure function; consumed by `ApiTranslator`.
- **`lib/translation/api_translator.dart`** — `ApiTranslator implements Translator`: OpenAI-compatible `/chat/completions` with SSE streaming; the only code that touches HTTP. Also `testOnlineConnection` and `fetchOnlineModels`.
- **`lib/translation/translator_factory.dart`** — `defaultTranslatorFactory(AppSettings)` builds an `ApiTranslator` from `settings.online`.
- **`lib/settings/app_settings.dart`** — `AppSettings` (themeMode + current `ApiProvider` + per-provider configs) + `ApiProvider` enum + `ProviderPreset`/`ProviderConfig` + resolved `OnlineConfig` (immutable, value-equal).
- **`lib/settings/settings_store.dart`** — persistence: non-secret fields in `shared_preferences`, per-provider API keys in Keychain via `flutter_secure_storage` (`SecretStore` port + `KeychainSecretStore`). Keychain reads only happen for providers flagged as having a stored key, so an unconfigured launch makes zero keychain access.
- **`lib/settings/settings_controller.dart`** — `ChangeNotifier` holding current `AppSettings`; `load()` / `update()` (in-memory) / `persist()` (write on settings exit).
- **`lib/settings/settings_page.dart`** — settings dialog: appearance (theme) segmented control + online section (provider dropdown, Base URL for custom, API Key, model dropdown with live model fetch, test-connection).
- **`lib/translation_page.dart`** — the single-page UI. `TranslationPage` is stateful, consumes the `Translator` stream incrementally (debounced 800 ms), renders connection state. Gear icon → settings dialog; status bar reflects online connection + model name; rebuilds the translator on settings change. UI split into private widgets: `_TextArea`, `_Divider`, `_ResultArea`, `_StatusBar`. Takes an optional `Translator` for test injection.
- **`macos/Runner/MainFlutterWindow.swift`** — window setup; handles MethodChannel `nativee/window` `setBrightness` to recolor the titlebar/background (`1e1e2e`+darkAqua vs `eff1f5`+aqua, matching `AppColors`).

### Key design decisions

- The `Translator` interface keeps the HTTP path isolated, so ~95% of the code is transport-agnostic and unit-testable with `FakeTranslator`.
- Translation is **streamed**: `translate` returns `Stream<String>`; the UI accumulates chunks. New input cancels the in-flight generation.
- **Theme-aware throughout**: colors come from the `AppColors` `ThemeExtension`; the native titlebar is kept in sync via the `nativee/window` channel so it never mismatches the body in light/dark/system modes.
- Input is capped at 2000 characters; the character counter is rendered manually (Flutter's built-in `counterText` is hidden).
- **Online-only.** Network is the only data path. Each provider's config (key/model, plus Base URL for custom) is stored independently so switching providers needs no re-entry. API keys live in the macOS Keychain, never in prefs or logs.

## Testing

Tests use hand-written fakes — `test/support/fake_translator.dart` for widget tests. No real network. Widget tests inject a `FakeTranslator` and drive streaming via `emit` / `finish` / `fail`. The 800 ms debounce is tested by pumping `Duration(milliseconds: 900)`. `ApiTranslator` uses `MockClient` from `package:http/testing.dart` for all tests. Settings storage uses `FakeSecretStore` (in-memory) + `SharedPreferences.setMockInitialValues`. All tests are offline. The native titlebar sync is validated manually (not unit-covered).
