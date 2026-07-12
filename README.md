# SpecBridge

[![CI](https://github.com/benjamintaito/spec_bridge/actions/workflows/ci.yml/badge.svg)](https://github.com/benjamintaito/spec_bridge/actions/workflows/ci.yml)
[![Gem Version](https://badge.fury.io/rb/spec_bridge.svg)](https://rubygems.org/gems/spec_bridge)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE.txt)

SpecBridge closes the confidence loop in [Spec-Driven Development](https://github.com/github/spec-kit):
it checks whether a Rails model actually implements — and is actually tested against —
the requirements listed in a [GitHub Spec Kit](https://github.com/github/spec-kit) `spec.md`.

Spec Kit gets an AI coding agent from a spec to working code. SpecBridge answers the
question that workflow leaves open: did the implementation actually satisfy the spec,
and is there a test proving it?

## How it works

1. **Parse** — reads a Spec Kit `spec.md` and extracts its `FR-xxx` (Functional
   Requirements) and `SC-xxx` (Success Criteria), including which ones are still
   marked `[NEEDS CLARIFICATION]`.
2. **Analyze** — uses ActiveRecord reflection to see what a model actually declares:
   validations, associations, callbacks.
3. **Match** — cross-references each requirement's keywords against the analyzed
   code and against your existing RSpec files. Ambiguous cases (no keyword overlap
   either way) can optionally be handed to an LLM to break the tie.
4. **Report** — prints a gap report: what's covered, what's implemented but
   untested, what's not implemented at all.

```
✓ FR-001: "System MUST validate that email is unique"
  -> implemented and covered by a spec

⚠ FR-002: "System MUST enforce a minimum password length"
  -> implemented, but no spec exercises it

✗ FR-003: "System MUST support two factor authentication"
  -> not implemented and not tested

Summary: 1/3 requirements fully covered.
```

### Report statuses

| Icon | Status | Meaning |
|------|--------|---------|
| ✓ | `covered` | Implemented and covered by a spec |
| ⚠ | `missing_spec` | Implemented, but no spec exercises it |
| ✗ | `missing_implementation` | Referenced in a spec, but no implementation found |
| ⚠ | `partial` | Unclear from static analysis — needs manual review |
| ✗ | `missing` | Not implemented and not tested |

Requirements still marked `[NEEDS CLARIFICATION]` in the spec.md are flagged
in the report so you resolve the spec before trusting the verdict.

## Requirements

- Ruby >= 3.2
- ActiveRecord >= 7.0 (the analyzer reflects off live model classes)

## Installation

```bash
bundle add spec_bridge
```

## Usage

Inside a Rails app that used Spec Kit (so you have `specs/<feature>/spec.md`):

```bash
rails spec_bridge:verify FEATURE=001-user-authentication MODEL=User
```

By default it searches `spec/models/*_spec.rb` for test evidence; override
with `SPEC_GLOB`:

```bash
rails spec_bridge:verify FEATURE=001-user-authentication MODEL=User SPEC_GLOB="spec/**/*_spec.rb"
```

Or drive it directly from Ruby:

```ruby
runner = SpecBridge::Runner.new(
  spec_md_path: "specs/001-user-authentication/spec.md",
  model_class: User,
  spec_glob: "spec/models/*_spec.rb"
)
puts runner.call
```

### Optional: LLM-assisted matching

By default, matching is purely keyword-based — fast, free, deterministic. If a
requirement has no keyword overlap with either the code or existing specs,
SpecBridge normally reports it `missing`. To have those ambiguous cases reviewed
by an LLM instead:

```ruby
runner = SpecBridge::Runner.new(
  spec_md_path: "...",
  model_class: User,
  spec_glob: "...",
  llm_client: SpecBridge::LlmClient.new(api_key: ENV["ANTHROPIC_API_KEY"])
)
```

The LLM never overrides evidence the static analysis already found — it only
resolves cases where the deterministic pass found nothing, and its verdict is
always reported as `partial` (needs manual review), never as a hard `covered`.

## Development

```bash
bin/setup          # install dependencies
bundle exec rspec  # run the test suite
bin/console        # interactive prompt
```

## Contributing

Bug reports and pull requests are welcome on GitHub at
<https://github.com/benjamintaito/spec_bridge>. See
[CONTRIBUTING.md](CONTRIBUTING.md) for guidelines. This project is intended to
be a safe, welcoming space for collaboration, and contributors are expected to
adhere to the [code of conduct](CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the
[MIT License](LICENSE.txt).
