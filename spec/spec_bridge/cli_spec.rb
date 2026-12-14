# frozen_string_literal: true

require "stringio"
require "tmpdir"

RSpec.describe SpecBridge::CLI do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }
  let(:root) { File.expand_path("..", __dir__) } # the spec/ directory
  let(:base_args) { %w[--spec fixtures/user_feature_spec.md --tests fixtures/specs/*_fixture.rb] }

  def run(*args)
    described_class.new(args, out: out, err: err, root: root).run
  end

  it "prints the report and exits 1 when requirements are not covered" do
    expect(run(*base_args, "--model", "User")).to eq(1)
    expect(out.string).to include("Analyzing", "✓ FR-001", "Summary: 1/3 requirements fully covered.")
    expect(err.string).to eq("")
  end

  it "exits 0 when everything is covered" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "spec.md"), "- **FR-001**: System MUST validate that email is unique\n")
      status = run("--spec", File.join(dir, "spec.md"), "--tests", "fixtures/specs/*_fixture.rb", "--model", "User")
      expect(status).to eq(0)
    end
  end

  it "exits 0 with --no-fail even when there are gaps" do
    expect(run(*base_args, "--model", "User", "--no-fail")).to eq(0)
  end

  it "accepts several comma-separated models" do
    expect(run(*base_args, "--model", "User,Session")).to eq(1)
    expect(err.string).to eq("")
  end

  it "filters by requirement type" do
    run("--spec", "fixtures/sample_spec.md", "--model", "User", "--only", "SC")
    expect(out.string).to include("SC-001").and exclude("FR-001")
  end

  it "prints warnings to stderr" do
    run("--spec", "fixtures/user_feature_spec.md", "--model", "User", "--tests", "nothing/*.rb")
    expect(err.string).to include("warning: No test files matched")
  end

  it "loads files given with --require before resolving the model" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "late_model.rb"), "class LateModel < ActiveRecord::Base; self.table_name = 'users'; end\n")
      status = described_class.new(
        ["--spec", File.join(root, "fixtures/user_feature_spec.md"), "--require", "./late_model.rb", "--model", "LateModel"],
        out: out, err: err, root: dir
      ).run
      expect(status).to eq(1)
      expect(out.string).to include("FR-001")
    end
  end

  describe "errors (exit status 2)" do
    {
      "a missing --spec" => [%w[--model User], /--spec is required/],
      "a missing --model" => [%w[--spec fixtures/sample_spec.md], /--model is required/],
      "a spec.md that does not exist" => [%w[--spec nope.md --model User], /no spec.md found/],
      "an unknown model" => [%w[--spec fixtures/sample_spec.md --model Nope], /model Nope is not defined/],
      "a constant that is not a model" => [%w[--spec fixtures/sample_spec.md --model String], /not an ActiveRecord model/],
      "an unknown option" => [%w[--frobnicate], /invalid option/],
      "an invalid --only value" => [%w[--spec fixtures/sample_spec.md --model User --only XX], /invalid argument/],
      "a file that cannot be required" => [%w[--spec fixtures/sample_spec.md --model User --require ./nope.rb], /cannot load/]
    }.each do |name, (args, message)|
      it "reports #{name}" do
        expect(run(*args)).to eq(2)
        expect(err.string).to match(message)
        expect(out.string).to eq("")
      end
    end

    it "refuses --llm without an API key instead of silently skipping it" do
      saved = ENV.delete("ANTHROPIC_API_KEY")
      expect(run(*base_args, "--model", "User", "--llm")).to eq(2)
      expect(err.string).to include("ANTHROPIC_API_KEY")
    ensure
      ENV["ANTHROPIC_API_KEY"] = saved
    end
  end

  it "uses the LLM for ambiguous requirements when --llm is given" do
    saved = ENV.to_h.slice("ANTHROPIC_API_KEY", "ANTHROPIC_BASE_URL")
    with_fake_api(body: api_message(text_block("MISSING"))) do |base_url, requests|
      ENV["ANTHROPIC_API_KEY"] = "test-key"
      ENV["ANTHROPIC_BASE_URL"] = base_url
      expect(run(*base_args, "--model", "User", "--llm", "--llm-model", "claude-sonnet-5-5")).to eq(1)
      # Only FR-003 has no evidence either way; FR-001 and FR-002 are settled.
      expect(requests.size).to eq(1)
      expect(JSON.parse(requests.pop[:body])["model"]).to eq("claude-sonnet-5-5")
      expect(out.string).to include("LLM: found nothing related")
    end
  ensure
    %w[ANTHROPIC_API_KEY ANTHROPIC_BASE_URL].each { |key| ENV[key] = saved[key] }
  end

  it "prints help and version" do
    expect(run("--help")).to eq(0)
    expect(out.string).to include("Usage: spec_bridge --spec PATH")
    expect(described_class.new(["--version"], out: out, err: err).run).to eq(0)
    expect(out.string).to include("spec_bridge #{SpecBridge::VERSION}")
  end
end
