# SpecBridge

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

## Installation

```bash
bundle add spec_bridge
```

## Usage

Inside a Rails app that used Spec Kit (so you have `specs/<feature>/spec.md`):

```bash
rails spec_bridge:verify FEATURE=001-user-authentication MODEL=User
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
bin/setup
bundle exec rspec
```

## License

MIT.
