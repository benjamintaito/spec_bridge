# Contributing to SpecBridge

Thanks for your interest in contributing! Bug reports, feature requests, and
pull requests are all welcome.

## Reporting bugs

Open an issue at
[github.com/benjamintaito/spec_bridge/issues](https://github.com/benjamintaito/spec_bridge/issues)
and include:

- The Ruby, Rails, and SpecBridge versions you're using.
- The relevant fragment of your `spec.md` (or a minimal reproduction).
- What you expected the report to say vs. what it actually said.

## Development setup

```bash
git clone https://github.com/benjamintaito/spec_bridge.git
cd spec_bridge
bin/setup          # installs dependencies
bundle exec rspec  # runs the test suite
bin/console        # interactive prompt to experiment
```

Ruby >= 3.2 is required. The test suite uses an in-memory SQLite database, so
no external services are needed.

## Pull requests

1. Fork the repo and create your branch from `main`.
2. Add tests for any behavior change — the suite in `spec/` mirrors the
   `lib/spec_bridge/` layout, one spec file per class.
3. Make sure `bundle exec rspec` passes.
4. Keep the scope tight: one logical change per PR.
5. Update `CHANGELOG.md` under the `Unreleased` heading.

### A note on the LLM integration

The deterministic keyword matcher is the source of truth. The optional
`LlmClient` only breaks ties on ambiguous cases and its verdict is always
capped at `:partial`. Please preserve that invariant in any change: the LLM
must never upgrade a requirement to `:covered` or override static evidence.

## Code of Conduct

This project follows the [Contributor Covenant](CODE_OF_CONDUCT.md). By
participating, you are expected to uphold it.
