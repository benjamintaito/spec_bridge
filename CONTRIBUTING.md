# Contributing to SpecBridge

Bug reports, feature requests and pull requests are welcome.

## Reporting bugs

Open an issue at
[github.com/benjamintaito/spec_bridge/issues](https://github.com/benjamintaito/spec_bridge/issues)
and include:

- The Ruby, Rails, and SpecBridge versions you're using.
- The relevant fragment of your `spec.md` (or a minimal reproduction).
- The model declarations involved (validations, associations, callbacks).
- What you expected the report to say vs. what it actually said.

## Development setup

```bash
git clone https://github.com/benjamintaito/spec_bridge.git
cd spec_bridge
bin/setup          # installs dependencies
bundle exec rake   # runs the test suite and the linter
bin/console        # interactive prompt to experiment
```

Ruby >= 3.2 is required. The test suite uses an in-memory SQLite database and
a local fake of the Anthropic API, so it needs no external services, no
network and no API key.

To run the suite against a specific Rails series, set `ACTIVERECORD_VERSION`
(`7.0`, `7.1`, `7.2`, `8.0` or `8.1`) and reinstall:

```bash
rm -f Gemfile.lock
ACTIVERECORD_VERSION=7.2 bundle install
ACTIVERECORD_VERSION=7.2 bundle exec rspec
```

## Pull requests

1. Fork the repo and create your branch from `main`.
2. Add tests for any behavior change — the suite in `spec/` mirrors the
   `lib/spec_bridge/` layout, one spec file per class.
3. Make sure `bundle exec rake` passes (RSpec and
   [Standard](https://github.com/standardrb/standard); `bundle exec rake
   standard:fix` formats the code).
4. Keep the scope tight: one logical change per PR.
5. Update `CHANGELOG.md` under the `Unreleased` heading.
6. If the change alters the report, re-run the example in `examples/accounts`
   and update the output shown in the README.

### A note on the LLM integration

The deterministic keyword matcher is the source of truth. The optional
`LlmClient` only arbitrates ambiguous cases and its verdict is always capped
at `:partial`. Please preserve these invariants in any change:

- the LLM never upgrades a requirement to `:covered`;
- it never overrides strong static evidence;
- a failed or malformed response leaves the keyword verdict untouched;
- only model declarations and test descriptions are sent, never source code.

## Code of Conduct

This project follows the [Contributor Covenant](CODE_OF_CONDUCT.md). By
participating, you are expected to uphold it.
