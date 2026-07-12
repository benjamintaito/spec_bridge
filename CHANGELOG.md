# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-07-12

### Added

- `SpecBridge::SpecMdParser`: extracts `FR-xxx` / `SC-xxx` requirements (and
  `[NEEDS CLARIFICATION]` markers) from GitHub Spec Kit `spec.md` files.
- `SpecBridge::CodebaseAnalyzer`: reflects validations, associations, and named
  callbacks off a live ActiveRecord model.
- `SpecBridge::RequirementMatcher`: deterministic keyword matching with
  evidence-strength weighting; optional LLM tie-breaking for ambiguous cases.
- `SpecBridge::LlmClient`: minimal Anthropic API client used only to
  disambiguate requirements with weak or no static evidence.
- `SpecBridge::ReportGenerator` and `SpecBridge::Runner`: end-to-end gap report.
- Rails integration: `rails spec_bridge:verify FEATURE=... MODEL=...` rake task
  via a Railtie.

[Unreleased]: https://github.com/benjamintaito/spec_bridge/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/benjamintaito/spec_bridge/releases/tag/v0.1.0
