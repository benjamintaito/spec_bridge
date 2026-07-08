# frozen_string_literal: true

RSpec.describe SpecBridge::CodebaseAnalyzer do
  let(:analysis) { described_class.analyze(User) }

  it "extracts validations with attribute and kind" do
    expect(analysis.validations).to include(
      a_hash_including(attribute: :email, kind: :presence),
      a_hash_including(attribute: :email, kind: :uniqueness),
      a_hash_including(attribute: :password_digest, kind: :length)
    )
  end

  it "captures validator options" do
    length_validation = analysis.validations.find { |v| v[:kind] == :length }
    expect(length_validation[:options][:minimum]).to eq(8)
  end

  it "extracts associations with macro and target class" do
    expect(analysis.associations).to include(
      a_hash_including(name: :sessions, macro: :has_many)
    )
  end

  it "extracts save callbacks" do
    expect(analysis.callbacks).to include(
      a_hash_including(chain: :save, filter: "normalize_email", callback_type: :before)
    )
  end

  it "does not leak another model's custom callbacks onto an unrelated model" do
    session_filters = described_class.analyze(Session).callbacks.map { |c| c[:filter] }
    expect(session_filters).not_to include("normalize_email")
  end
end
