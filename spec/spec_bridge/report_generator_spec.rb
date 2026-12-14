# frozen_string_literal: true

RSpec.describe SpecBridge::ReportGenerator do
  let(:covered_req) { SpecBridge::Requirement.new(id: "FR-001", type: :functional, text: "Emails must be unique") }
  let(:missing_req) { SpecBridge::Requirement.new(id: "FR-002", type: :functional, text: "Support 2FA") }

  let(:results) do
    [
      SpecBridge::MatchResult.new(requirement: covered_req, status: :covered, evidence: {}),
      SpecBridge::MatchResult.new(requirement: missing_req, status: :missing, evidence: {})
    ]
  end

  subject(:report) { described_class.new(results).render }

  it "renders one line per requirement with its id and text" do
    expect(report).to include("FR-001", "Emails must be unique", "FR-002", "Support 2FA")
  end

  it "marks covered requirements with a check" do
    expect(report).to include("✓ FR-001")
  end

  it "marks missing requirements with an X" do
    expect(report).to include("✗ FR-002")
  end

  it "renders a summary count of covered requirements" do
    expect(report).to include("Summary: 1/2 requirements fully covered.")
  end

  it "breaks the summary down by status" do
    expect(report).to include("1 covered, 1 missing.")
  end

  it "handles an empty result set" do
    expect(described_class.new([]).render).to eq("No requirements found in spec.md.\n")
  end

  it "handles results built without evidence" do
    result = SpecBridge::MatchResult.new(requirement: covered_req, status: :covered)
    expect(described_class.new([result]).render).to include("✓ FR-001")
  end

  describe "evidence" do
    let(:evidence) do
      {code: %w[email unique], spec: %w[email], code_source: "User", spec_source: "spec/models/user_spec.rb", llm_verdict: "COVERED"}
    end

    subject(:report) do
      described_class.new([SpecBridge::MatchResult.new(requirement: covered_req, status: :partial, evidence: evidence)]).render
    end

    it "shows the matched words and where they were found" do
      expect(report).to include("code: User (email, unique)", "spec: spec/models/user_spec.rb (email)")
    end

    it "says so when the verdict went through the LLM" do
      expect(report).to include("LLM: looks covered, but static analysis could not confirm it")
    end

    it "omits the source when it has no name" do
      result = SpecBridge::MatchResult.new(requirement: covered_req, status: :missing_implementation, evidence: {code: [], spec: %w[email]})
      expect(described_class.new([result]).render).to include("     spec: (email)").and exclude("code:")
    end
  end

  describe "requirements still marked [NEEDS CLARIFICATION]" do
    let(:unclear_req) do
      SpecBridge::Requirement.new(
        id: "FR-003", type: :functional,
        text: "System MUST authenticate users via [NEEDS CLARIFICATION: auth method]",
        needs_clarification: true
      )
    end

    it "flags them in the report" do
      report = described_class.new(
        [SpecBridge::MatchResult.new(requirement: unclear_req, status: :missing, evidence: {})]
      ).render

      expect(report).to include("still marked [NEEDS CLARIFICATION]")
    end

    it "does not flag resolved requirements" do
      expect(report).not_to include("NEEDS CLARIFICATION")
    end
  end
end
