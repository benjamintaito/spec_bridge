# frozen_string_literal: true

RSpec.describe SpecBridge::RequirementMatcher do
  let(:analysis) { SpecBridge::CodebaseAnalyzer.analyze(User) }
  let(:email_uniqueness) do
    SpecBridge::Requirement.new(id: "FR-001", type: :functional, text: "System MUST validate that email is unique")
  end
  let(:two_factor_auth) do
    SpecBridge::Requirement.new(id: "FR-002", type: :functional, text: "System MUST support two factor authentication")
  end

  describe "when code and spec both cover the requirement" do
    it "returns :covered" do
      matcher = described_class.new(analysis: analysis, spec_files: ["describe 'email uniqueness' do end"])
      result = matcher.match([email_uniqueness]).first

      expect(result.status).to eq(:covered)
      expect(result).to be_covered
    end
  end

  describe "when code implements it but no spec exercises it" do
    it "returns :missing_spec" do
      matcher = described_class.new(analysis: analysis, spec_files: [])
      result = matcher.match([email_uniqueness]).first

      expect(result.status).to eq(:missing_spec)
    end
  end

  describe "when a spec references it but no implementation is found" do
    it "returns :missing_implementation when at least two keywords match" do
      matcher = described_class.new(analysis: nil, spec_files: ["it 'has a unique email' do end"])
      result = matcher.match([email_uniqueness]).first

      expect(result.status).to eq(:missing_implementation)
    end
  end

  describe "when only a single generic keyword coincidentally matches" do
    let(:two_factor_for_admins) do
      SpecBridge::Requirement.new(
        id: "FR-003", type: :functional,
        text: "System MUST support two factor authentication for admin users"
      )
    end

    it "does not report a confident verdict off one weak keyword match" do
      # "admin" is the only keyword this fixture happens to share with the
      # requirement text, and it's almost certainly an unrelated coincidence
      # (e.g. a `users(:admin)` fixture in an unrelated test, not an actual
      # 2FA test).
      matcher = described_class.new(analysis: analysis, spec_files: ["otro = users(:admin)"])
      result = matcher.match([two_factor_for_admins]).first

      expect(result.status).to eq(:partial)
    end

    it "asks the llm_client to disambiguate when one is configured" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "MISSING")
      matcher = described_class.new(analysis: analysis, spec_files: ["otro = users(:admin)"], llm_client: llm_client)

      result = matcher.match([two_factor_for_admins]).first

      expect(llm_client).to have_received(:classify)
      expect(result.status).to eq(:missing)
    end

    it "passes the weak evidence to the llm_client as context" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "MISSING")
      matcher = described_class.new(analysis: analysis, spec_files: ["otro = users(:admin)"], llm_client: llm_client)

      matcher.match([two_factor_for_admins])

      expect(llm_client).to have_received(:classify)
        .with(two_factor_for_admins, context: [a_string_including("admin")])
    end

    it "keeps the deterministic :partial verdict if the llm_client raises" do
      llm_client = instance_double(SpecBridge::LlmClient)
      allow(llm_client).to receive(:classify).and_raise(SpecBridge::LlmClient::RequestError)
      matcher = described_class.new(analysis: analysis, spec_files: ["otro = users(:admin)"], llm_client: llm_client)

      result = matcher.match([two_factor_for_admins]).first

      expect(result.status).to eq(:partial)
    end
  end

  describe "keyword extraction with alphanumeric tokens" do
    let(:two_factor_shorthand) do
      SpecBridge::Requirement.new(id: "FR-004", type: :functional, text: "System MUST support 2FA login")
    end

    it "keeps tokens like '2fa' instead of splitting off the digit" do
      matcher = described_class.new(analysis: nil, spec_files: ["describe '2fa login support' do end"])
      result = matcher.match([two_factor_shorthand]).first

      expect(result.status).to eq(:missing_implementation)
    end
  end

  describe "when neither code nor spec has evidence and no llm_client is given" do
    it "returns :missing" do
      matcher = described_class.new(analysis: analysis, spec_files: [])
      result = matcher.match([two_factor_auth]).first

      expect(result.status).to eq(:missing)
    end
  end

  describe "when neither has evidence but an llm_client is given" do
    it "maps a COVERED verdict to :partial, not :covered, since there's no hard evidence" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "COVERED")
      matcher = described_class.new(analysis: analysis, spec_files: [], llm_client: llm_client)

      result = matcher.match([two_factor_auth]).first

      expect(result.status).to eq(:partial)
    end

    it "maps a MISSING verdict to :missing" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "MISSING")
      matcher = described_class.new(analysis: analysis, spec_files: [], llm_client: llm_client)

      result = matcher.match([two_factor_auth]).first

      expect(result.status).to eq(:missing)
    end

    it "falls back to :missing if the llm_client raises" do
      llm_client = instance_double(SpecBridge::LlmClient)
      allow(llm_client).to receive(:classify).and_raise(SpecBridge::LlmClient::ConfigurationError)
      matcher = described_class.new(analysis: analysis, spec_files: [], llm_client: llm_client)

      result = matcher.match([two_factor_auth]).first

      expect(result.status).to eq(:missing)
    end
  end
end
