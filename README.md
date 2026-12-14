# SpecBridge

[![CI](https://github.com/benjamintaito/spec_bridge/actions/workflows/ci.yml/badge.svg)](https://github.com/benjamintaito/spec_bridge/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE.txt)

SpecBridge checks a Rails model against the requirements of a
[GitHub Spec Kit](https://github.com/github/spec-kit) `spec.md` and tells you,
requirement by requirement, whether it is implemented and whether a test
mentions it.

## The problem

Spec-Driven Development with Spec Kit takes a feature from a written spec to
code produced by a coding agent. The spec lists numbered requirements
(`FR-001`, `SC-001`, ...). Once the agent says it is done, nothing connects
those numbers back to the code: you still have to read the diff to find out
whether `FR-004` was built, and whether any test would fail if it broke.

SpecBridge automates the first pass of that review. It does not prove that a
requirement is satisfied. It points at the ones that have no trace in the model
or in the tests, so you know where to look first.

## How it works

```mermaid
flowchart LR
    spec["specs/&lt;feature&gt;/spec.md"] --> parser["SpecMdParser<br/>FR-xxx and SC-xxx"]
    models["ActiveRecord models"] --> analyzer["CodebaseAnalyzer<br/>reflection, no source parsing"]
    tests["Test files"] --> matcher
    parser --> matcher["RequirementMatcher<br/>keyword evidence per source"]
    analyzer --> matcher
    matcher -. "ambiguous only, optional" .-> llm["LlmClient<br/>Anthropic API"]
    llm -.-> matcher
    matcher --> report["ReportGenerator<br/>report and exit status"]
```

1. **Parse.** `SpecMdParser` reads the `FR-xxx` and `SC-xxx` lines of a
   `spec.md`, including the ones still marked `[NEEDS CLARIFICATION]`. It
   accepts the formatting variants agents produce (`**FR-001:**`, `* FR-001 -`,
   numbered lists, checkboxes, text wrapped over several lines) and ignores
   HTML comments and code blocks.
2. **Analyze.** `CodebaseAnalyzer` asks each model class what it declares:
   validations (including `validates_with` and conditional ones), associations,
   the callbacks your code registered, enums and column names. It uses
   ActiveRecord reflection on the loaded class, so concerns and inherited
   declarations are included.
3. **Match.** `RequirementMatcher` reduces each requirement to its distinctive
   words and looks for them in each model and in each test file.
4. **Arbitrate (optional).** Requirements with weak or no evidence can be sent
   to an LLM. Its answer can never produce a "covered" verdict.
5. **Report.** One verdict per requirement, the words that matched and where,
   and an exit status you can use in CI.

## Installation

SpecBridge is not published on RubyGems yet. Install it from GitHub:

```ruby
# Gemfile
group :development, :test do
  gem "spec_bridge", github: "benjamintaito/spec_bridge"
end
```

Requirements: Ruby 3.2 or newer and ActiveRecord 7.0 to 8.1.

## Quick start

In a Rails app that has `specs/<feature>/spec.md`:

```bash
bin/rails spec_bridge:verify FEATURE=001-user-accounts MODEL=Account,Session
```

Outside Rails, or when you want explicit paths, use the executable. `--require`
loads whatever defines your models:

```bash
bundle exec spec_bridge \
  --spec specs/001-user-accounts/spec.md \
  --require ./config/environment \
  --model Account,Session \
  --tests "spec/**/*_spec.rb"
```

From Ruby:

```ruby
result = SpecBridge::Runner.new(
  spec_md_path: "specs/001-user-accounts/spec.md",
  model_class: [Account, Session],
  spec_glob: "spec/models/**/*_spec.rb"
).run

puts result.report
result.success?   # true when every requirement is covered
result.gaps       # the MatchResult of each requirement that is not
result.warnings   # duplicate ids, no test files found, LLM errors
```

## Example

[`examples/accounts`](examples/accounts) contains a small spec, two models and
a test file. This is the unedited output of running SpecBridge on it:

```console
$ cd examples/accounts
$ bundle exec spec_bridge --spec specs/001-user-accounts/spec.md --require ./models.rb \
    --model Account,Session --tests "spec/**/*_spec.rb"
Analyzing specs/001-user-accounts/spec.md...

✓ FR-001: "Every account MUST have a unique email"
  -> implemented and covered by a spec
     code: Account (unique, email)
     spec: spec/models/account_spec.rb (unique, email)

⚠ FR-002: "Passwords MUST be at least 12 characters long"
  -> unclear from static analysis — needs manual review
     code: Account (passwords, characters, long)
     spec: spec/models/account_spec.rb (passwords)

⚠ FR-003: "Email addresses MUST be normalized to lowercase before saving"
  -> unclear from static analysis — needs manual review
     code: Account (email, normalized)
     spec: spec/models/account_spec.rb (email, normalized, lowercase)

✓ FR-004: "Accounts MUST have a role: member or admin"
  -> implemented and covered by a spec
     code: Account (role, member, admin)
     spec: spec/models/account_spec.rb (role, member, admin)

✗ FR-005: "Accounts MUST be locked after five failed sign-in attempts"
  -> not implemented and not tested

✗ FR-006: "Sessions MUST expire after [NEEDS CLARIFICATION: session lifetime not specified]"
  -> not implemented and not tested
  -> still marked [NEEDS CLARIFICATION] in spec.md — resolve it there first

✗ SC-001: "Visitors can create an account in under 1 minute"
  -> not implemented and not tested

Summary: 2/7 requirements fully covered.
         2 covered, 2 to review, 3 missing.
$ echo $?
1
```

Reading it against the example code:

- `FR-001` and `FR-004` are right: the validation and the enum exist and the
  test file exercises both.
- `FR-002` is the useful catch. The length validation exists, but no test
  checks it; the test file only happens to pass a `password:` when building
  records. One matching word is not enough for a verdict, so it is flagged for
  review instead of being called tested.
- `FR-003` is implemented (`before_validation :normalize_email`) and tested,
  yet the model only shares two of the requirement's five words, so the code
  side stays below the threshold. This is the conservative side of keyword
  matching: it asks you to look instead of guessing.
- `FR-005` and `FR-006` are really missing.
- `SC-001` is a timing goal. Nothing in a model can show it; see
  [Limits](#limits).

## Verdicts

| Icon | Status | Meaning | Counts as covered |
|------|--------|---------|-------------------|
| ✓ | `covered` | Strong evidence in a model and in a test file | yes |
| ⚠ | `missing_spec` | Strong evidence in a model, none in the tests | no |
| ✗ | `missing_implementation` | Strong evidence in a test file, none in the models | no |
| ⚠ | `partial` | Some evidence, not enough to decide. Needs a person | no |
| ✗ | `missing` | No evidence anywhere | no |

How evidence is weighed:

- A requirement is reduced to keywords: lowercased, split on punctuation,
  stemmed (`accounts` and `account` are the same word, so are `unique` and
  `uniqueness`), without generic words (`system`, `must`, `users`, `support`,
  `validate`, ...), bare numbers, the text of a `[NEEDS CLARIFICATION]` marker
  and the names of the models being analyzed.
- Keywords are matched as whole words, against one source at a time: one model
  or one test file. Words scattered over several files are not added up.
- Evidence is **strong** when one source contains more than half of the
  keywords, and at least two. Anything less is **weak**. The exception is a
  requirement that has a single keyword to begin with: finding it counts as
  strong.
- Weak evidence on either side gives `partial`, never `covered` or `missing`.
  A requirement made only of generic words also gives `partial`.
- A requirement still marked `[NEEDS CLARIFICATION]` gets its verdict plus a
  note telling you to resolve the spec first.

## Limits

SpecBridge matches words. It does not understand the requirement, read method
bodies or run anything.

- **It only sees models.** Controllers, jobs, mailers, policies and plain Ruby
  objects are invisible. A requirement implemented in a service object shows
  up as `missing` or `missing_implementation`.
- **It only sees declarations.** A validation written inside a method, or
  logic in a callback body, is known only by the method's name.
- **A test "exercising" a requirement means the file contains its words.**
  The test may not assert the behaviour, and it may be failing.
- **Different vocabulary defeats it.** "Nobody can register twice with the
  same address" shares no keyword with `validates :email, uniqueness: true`.
  A few synonyms are built in for validations (`required` for presence,
  `unique` for uniqueness); beyond that you get `missing` or `partial`. This
  is the case the optional LLM step is for.
- **Shared vocabulary fools it.** In a model with `email` and `password`
  columns, a short requirement such as "Email a password reminder" would be
  reported as implemented.
- **Success criteria are mostly out of reach.** `SC-xxx` lines are usually
  measurable outcomes (response times, completion rates). They are matched
  the same way and will normally come out as `missing`. Use `--only FR` to
  leave them out.
- **English only.** The stopword list and the stemmer assume English specs.

Treat `covered` as "probably fine, worth a glance" and everything else as a
list of places to check.

## Configuration

### Rake task

```bash
bin/rails spec_bridge:verify FEATURE=001-user-accounts MODEL=Account
```

| Variable | Meaning | Default |
|----------|---------|---------|
| `FEATURE` | Directory under `specs/` holding the `spec.md` | required unless `SPEC` is set |
| `SPEC` | Path to a `spec.md`, instead of `FEATURE` | |
| `MODEL` | Model class name, or several separated by commas | required |
| `SPEC_GLOB` | Test files to search | `spec/models/**/*_spec.rb` and `test/models/**/*_test.rb` |
| `ONLY` | `FR` or `SC` | both |
| `LLM` | `1` to enable the LLM step | off |
| `FAIL_ON_GAPS` | `0` to exit 0 even with gaps | on |

### Executable

```text
Usage: spec_bridge --spec PATH --model NAME[,NAME...] [options]

    -s, --spec PATH                  Spec Kit spec.md to verify
    -m, --model NAMES                ActiveRecord model(s) implementing the feature
    -t, --tests GLOB                 Test files to search; repeatable
                                     (default: spec/models/**/*_spec.rb, test/models/**/*_test.rb)
    -r, --require FILE               Ruby file to load first, e.g. ./config/environment
        --only TYPE                  Verify only FR or only SC requirements
        --llm                        Let an LLM arbitrate ambiguous requirements (needs ANTHROPIC_API_KEY)
        --llm-model ID               Model to use with --llm (default: claude-haiku-5-5)
        --no-fail                    Exit 0 even when requirements are not covered
    -v, --version                    Print the version
    -h, --help                       Print this help
```

### Exit status

| Status | Meaning |
|--------|---------|
| 0 | Every requirement is covered (or `--no-fail` / `FAIL_ON_GAPS=0` was given) |
| 1 | At least one requirement is not covered, or the `spec.md` has no requirements |
| 2 | The run could not start: missing option, unreadable `spec.md`, unknown model, `--llm` without an API key |

### Optional LLM step

Without it, SpecBridge makes no network requests. With `--llm` (or `LLM=1`, or
`llm_client:` in Ruby), requirements whose evidence is weak or absent are sent
to the Anthropic Messages API, one request
each. Requirements the keyword pass already settled are never sent.

| Environment variable | Meaning | Default |
|----------------------|---------|---------|
| `ANTHROPIC_API_KEY` | API key. Required for the LLM step | |
| `SPEC_BRIDGE_LLM_MODEL` | Model id | `claude-haiku-5-5` |
| `ANTHROPIC_BASE_URL` | API endpoint, for a proxy or gateway | `https://api.anthropic.com` |

```ruby
SpecBridge::Runner.new(
  spec_md_path: "specs/001-user-accounts/spec.md",
  model_class: Account,
  spec_glob: "spec/**/*_spec.rb",
  llm_client: SpecBridge::LlmClient.new(model: "claude-haiku-5-5")
)
```

What it sends: the requirement's id and text, one line per model declaration
(for example `Account: validates email: uniqueness`), column names, and the
descriptions of your tests (the strings given to `describe` and `it`), at most
80 lines. It does not send source code or file contents.

What its answer can do:

- `COVERED` or `PARTIAL` gives `partial`. The LLM cannot mark a requirement
  as covered.
- `MISSING` lowers an ambiguous verdict, but strong static evidence is kept:
  a requirement found in the model stays `missing_spec`.
- Anything else (an error, a timeout, a refusal, an answer that is not one of
  the three words) is discarded and the keyword verdict stands. After the
  first failure the remaining requirements are not sent, and a warning says
  so.

Any object that responds to `classify(requirement, context:)` and returns one
of the three words can be passed as `llm_client:`.

## Using it in CI

The task exits 1 while there are gaps, so it can gate a pull request once a
feature is meant to be complete:

```yaml
- name: Check the spec is implemented and tested
  run: bin/rails spec_bridge:verify FEATURE=001-user-accounts MODEL=Account,Session ONLY=FR
```

While the feature is in progress, add `FAIL_ON_GAPS=0` to get the report
without failing the build. Given the [limits](#limits), a strict gate works
best on specs whose requirements map to model rules.

## Development

```bash
bin/setup                  # bundle install
bundle exec rake           # tests and linter
bundle exec rspec          # tests only
bundle exec rake standard  # linter only (Standard)
bin/console                # IRB with the gem loaded
```

To test against one Rails series, set `ACTIVERECORD_VERSION` before
installing, for example `ACTIVERECORD_VERSION=7.2 bundle install`. CI runs
ActiveRecord 7.0, 7.1, 7.2, 8.0 and 8.1 on Ruby 3.2 to 4.0.

The tests need no network and no API key: `LlmClient` is tested against a
local socket server, and the Rails integration test boots a minimal
application in a subprocess.

## Roadmap

- Look beyond models: controllers, jobs and service objects.
- Match per test example instead of per file, and report the example.
- Read the acceptance scenarios (Given/When/Then) of each user story.
- Machine-readable output (JSON) for dashboards and PR comments.
- Publish to RubyGems.

## Contributing

Bug reports and pull requests are welcome at
<https://github.com/benjamintaito/spec_bridge>. See
[CONTRIBUTING.md](CONTRIBUTING.md); participants are expected to follow the
[code of conduct](CODE_OF_CONDUCT.md).

## License

MIT. See [LICENSE.txt](LICENSE.txt).
