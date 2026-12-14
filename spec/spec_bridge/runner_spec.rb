# frozen_string_literal: true

require "tmpdir"

RSpec.describe SpecBridge::Runner do
  let(:spec_md_path) { File.join(__dir__, "..", "fixtures", "user_feature_spec.md") }
  let(:spec_glob) { File.join(__dir__, "..", "fixtures", "specs", "*_fixture.rb") }

  subject(:report) do
    described_class.new(spec_md_path: spec_md_path, model_class: User, spec_glob: spec_glob).call
  end

  it "reports a requirement as covered when both code and an existing spec back it" do
    expect(report).to match(/✓ FR-001.*implemented and covered by a spec/m)
  end

  it "reports a requirement as missing a spec when only the code implements it" do
    expect(report).to match(/⚠ FR-002.*no spec exercises it/m)
  end

  it "reports a requirement as fully missing when neither code nor spec back it" do
    expect(report).to match(/✗ FR-003.*not implemented and not tested/m)
  end

  it "includes an accurate summary line" do
    expect(report).to include("Summary: 1/3 requirements fully covered.")
  end

  it "names the test file that provided the evidence, relative to the working directory" do
    expect(report).to include("spec: spec/fixtures/specs/user_coverage_fixture.rb (email, unique)")
  end

  describe "#run" do
    def run(**options)
      described_class.new(spec_md_path: spec_md_path, model_class: User, spec_glob: spec_glob, **options).run
    end

    it "returns the results and reports gaps" do
      result = run
      expect(result.results.map(&:status)).to eq(%i[covered missing_spec missing])
      expect(result.gaps.map { |gap| gap.requirement.id }).to eq(%w[FR-002 FR-003])
      expect(result).not_to be_success
      expect(result.warnings).to eq([])
    end

    it "succeeds only when every requirement is covered" do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "spec.md"), "- **FR-001**: System MUST validate that email is unique\n")
        result = described_class.new(spec_md_path: File.join(dir, "spec.md"), model_class: User, spec_glob: spec_glob).run
        expect(result).to be_success
      end
    end

    it "is not a success when the spec.md has no requirements" do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "spec.md"), "# Nothing yet\n")
        result = described_class.new(spec_md_path: File.join(dir, "spec.md"), model_class: User).run
        expect(result).not_to be_success
        expect(result.report).to eq("No requirements found in spec.md.\n")
      end
    end

    it "accepts several models and several globs" do
      result = described_class.new(
        spec_md_path: spec_md_path, model_class: [User, Session], spec_glob: [spec_glob, "/nonexistent/*.rb"]
      ).run
      expect(result.results.first.evidence[:code_source]).to eq("User")
    end

    it "can restrict the run to one requirement type" do
      sample = File.join(__dir__, "..", "fixtures", "sample_spec.md")
      ids = described_class.new(spec_md_path: sample, model_class: User, only: "sc").run.results.map { |r| r.requirement.id }
      expect(ids).to eq(%w[SC-001 SC-002])
    end

    it "rejects an unknown requirement type" do
      expect { run(only: "XX") }.to raise_error(SpecBridge::Error, /FR or SC/)
    end

    it "warns when the glob matches no test files" do
      result = run(spec_glob: "/nonexistent/**/*_spec.rb")
      expect(result.warnings).to contain_exactly(a_string_matching(/No test files matched/))
    end

    it "warns about duplicate requirement ids" do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "spec.md"), "- **FR-001**: One thing\n- **FR-001**: Another thing\n")
        result = described_class.new(spec_md_path: File.join(dir, "spec.md"), model_class: User).run
        expect(result.warnings).to contain_exactly(a_string_matching(/Duplicate requirement ids.*FR-001/))
      end
    end

    it "surfaces LLM failures as a warning instead of hiding them" do
      llm_client = instance_double(SpecBridge::LlmClient)
      allow(llm_client).to receive(:classify).and_raise(SpecBridge::LlmClient::RequestError, "API returned HTTP 529")
      result = run(llm_client: llm_client)

      expect(result.results.map(&:status)).to eq(%i[covered missing_spec missing])
      expect(result.warnings).to contain_exactly(a_string_matching(/HTTP 529/))
    end

    it "raises SpecBridge::Error for a missing spec.md" do
      expect { run(spec_md_path: "/nonexistent/spec.md") }.to raise_error(SpecBridge::Error)
    end
  end
end
