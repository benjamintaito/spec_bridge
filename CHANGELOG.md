# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `spec_bridge` executable (`--spec`, `--model`, `--tests`, `--require`,
  `--only`, `--llm`, `--llm-model`, `--no-fail`), usable outside Rails.
- Exit status for CI: 0 when every requirement is covered, 1 when there are
  gaps, 2 when the run cannot start. The rake task follows it; set
  `FAIL_ON_GAPS=0` to always exit 0.
- Rake task options: several models (`MODEL=User,Session`), `SPEC=path`,
  `ONLY=FR|SC` and `LLM=1`. Before, the task had no way to enable the LLM.
- `Runner#run` returns the report, the `MatchResult`s and warnings;
  `Runner` accepts several models and several globs.
- The report shows the words that matched and the model or test file they
  were found in, a breakdown by status, and whether the LLM was consulted.
- `CodebaseAnalyzer` also reports enums, column names, `before_validation`,
  `after_commit`/`after_rollback` and `after_touch` callbacks, callback
  objects, and whether an association is polymorphic or `through`.
- The LLM model is configurable (`SPEC_BRIDGE_LLM_MODEL`, `model:`), as are
  the endpoint (`ANTHROPIC_BASE_URL`) and the timeouts.
- Runnable example in `examples/accounts`.
- Standard as linter; CI matrix over Ruby 3.2–4.0 and ActiveRecord 7.0–8.1.

### Changed

- Keywords are matched as whole, stemmed words instead of substrings:
  "age" no longer matches "pages", and "accounts" now matches "account".
- Evidence is counted per model and per test file instead of pooled over
  all files, and is strong only when more than half of a requirement's
  keywords (at least two) are found in one source.
- The names of the analyzed models and more generic verbs (`validate`,
  `support`, `ensure`, ...) are no longer keywords. Bare numbers are dropped
  whatever their length.
- The default test glob of the rake task is `spec/models/**/*_spec.rb` plus
  `test/models/**/*_test.rb` (was `spec/models/*_spec.rb`).
- The LLM is shown the model's declarations and the descriptions of
  existing tests, capped at 80 lines, instead of only the matched keywords.
  It is no longer called when there is nothing to show it.
- Default LLM model is `claude-haiku-5-5` (was a hardcoded `claude-sonnet-5`).
- The gem's file list is explicit and no longer shells out to git.

### Fixed

- `SpecMdParser` missed requirements written as `**FR-001:**`, without bold,
  with `*` or numbered bullets, with a dash separator or behind a checkbox,
  and dropped the continuation lines of wrapped requirements.
- `SpecMdParser` read example requirements inside HTML comments and fenced
  code blocks as real ones.
- Reading a non-ASCII `spec.md` or test file failed when the default external
  encoding was not UTF-8 (for example `LANG=C` in CI).
- `CodebaseAnalyzer` crashed with `NoMethodError` on models using
  `validates_with`.
- `CodebaseAnalyzer` reported callbacks that Rails registers on its own
  (`autosave_associated_records_for_*`, `validate_associated_records_for_*`,
  `around_save_collection_association`, ...) as application callbacks, which
  made words such as "records" or "attributes" match any model with an
  association.
- A `MISSING` answer from the LLM could turn a requirement with strong
  evidence in the model into `missing`. Strong static evidence is now kept.
- `LlmClient` read an answer such as "NOT COVERED" as `COVERED`, and any
  unrecognized answer as `MISSING`, which downgraded ambiguous requirements
  to a confident verdict. Unrecognized answers are now discarded.
- `LlmClient` only read the first content block of the response, so models
  that return a thinking block first always produced `MISSING`.
- An empty `ANTHROPIC_API_KEY` was treated as configured.
- LLM failures were swallowed silently. They are now reported as a warning,
  and after the first failure the remaining requirements are not sent.
- A requirement with no distinctive words was reported as `missing`; it is
  now `partial`.
- `gem build` warned about duplicated metadata URIs.

### Removed

- `sig/spec_bridge.rbs`, which only declared `VERSION`.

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

[Unreleased]: https://github.com/benjamintaito/spec_bridge/compare/486420c10c136ea767948b2fe1acd4c069db92ac...HEAD
[0.1.0]: https://github.com/benjamintaito/spec_bridge/tree/486420c10c136ea767948b2fe1acd4c069db92ac
