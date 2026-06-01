# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## About

**nativee** is a Flutter macOS desktop app for offline Chinese↔English translation. Inference runs **in-process** via llama.cpp (a `qwen2.5:7b` GGUF model embedded in the app bundle) — no network, no API keys, no external services. Targets **Apple Silicon, macOS 11+**.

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

- **`lib/main.dart`** — entry point; `NativeeApp` sets up `MaterialApp` (Catppuccin Mocha dark theme, hardcoded hex) and mounts `TranslationPage`, injecting a `Translator`.
- **`lib/translation/translator.dart`** — core interfaces: `Translator` (streaming `translate`, `ModelState` via `ValueListenable`, `ensureLoaded`, `cancel`) and `LlamaEngine` (the inference port: `load`/`generate`/`cancel`); plus `ModelState` and `TranslationException`.
- **`lib/translation/llama_translator.dart`** — `LlamaTranslator implements Translator`: orchestrates an injected `LlamaEngine` + prompt builder and manages `ModelState`. Fully testable with fakes.
- **`lib/translation/prompt.dart`** — `buildTranslationPrompt(text, from, to)` pure function (zh↔en).
- **`lib/translation/model_locator.dart`** — `resolveModelPath()` asks the macOS side (MethodChannel `nativee/model`, handled in `macos/Runner/MainFlutterWindow.swift`) for the bundled GGUF's absolute path.
- **`lib/translation_page.dart`** — the single-page UI. `TranslationPage` is stateful, consumes the `Translator` stream incrementally (debounced 800 ms), and renders model-loading state. UI split into private widgets: `_LanguageRow`, `_LangDropdown`, `_TextArea`, `_Divider`, `_ResultArea`, `_StatusBar`. Takes an optional `Translator` for test injection.
- **`lib/translation/fllama_engine.dart`** *(pending)* — `FllamaEngine implements LlamaEngine`, the only code that touches `fllama`.

### Key design decisions

- The `Translator`/`LlamaEngine` split isolates the third-party engine, so ~95% of the code is engine-agnostic and unit-testable with `FakeTranslator` / `FakeLlamaEngine`.
- Translation is **streamed**: `translate` returns `Stream<String>`; the UI accumulates chunks. New input or a language swap cancels the in-flight generation.
- The model file (~4.7 GB GGUF) is embedded as a **macOS bundle resource** (a real path, mmap'd — not a Flutter asset) and fetched at build time (kept out of git).
- Fully offline: no network entitlements.
- Language swap copies the current result back to the input and re-triggers translation immediately.
- Input is capped at 2000 characters; the character counter is rendered manually (Flutter's built-in `counterText` is hidden).

## Testing

Tests use hand-written fakes — `test/support/fake_translator.dart` for widget tests, and a `FakeLlamaEngine` inside `llama_translator_test.dart`. No network, no real model. Widget tests inject a `FakeTranslator` and drive streaming via `emit` / `finish` / `fail`. The 800 ms debounce is tested by pumping `Duration(milliseconds: 900)`. Real inference is validated manually (needs the model + Apple Silicon + Metal), not in unit CI.
