# frozen_string_literal: true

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
end
