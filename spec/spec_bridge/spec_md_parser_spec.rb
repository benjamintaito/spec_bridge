# frozen_string_literal: true

RSpec.describe SpecBridge::SpecMdParser do
  let(:fixture_path) { File.join(__dir__, "..", "fixtures", "sample_spec.md") }
  let(:requirements) { described_class.parse(fixture_path) }

  it "extracts all functional requirements" do
    functional = requirements.select(&:functional?)
    expect(functional.map(&:id)).to eq(%w[FR-001 FR-002 FR-003 FR-004])
  end

  it "extracts all success criteria" do
    success_criteria = requirements.select(&:success_criterion?)
    expect(success_criteria.map(&:id)).to eq(%w[SC-001 SC-002])
  end

  it "captures the requirement text" do
    fr001 = requirements.find { |r| r.id == "FR-001" }
    expect(fr001.text).to eq("System MUST allow users to create accounts")
  end

  it "flags requirements marked as needing clarification" do
    fr004 = requirements.find { |r| r.id == "FR-004" }
    expect(fr004.needs_clarification).to be true
  end

  it "does not flag resolved requirements as needing clarification" do
    fr001 = requirements.find { |r| r.id == "FR-001" }
    expect(fr001.needs_clarification).to be false
  end

  it "returns an empty array for a spec.md with no requirements" do
    parser = described_class.new("# Feature Specification: Empty\n\nNo requirements here.\n")
    expect(parser.parse).to eq([])
  end
end
