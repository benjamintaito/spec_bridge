# frozen_string_literal: true

RSpec.describe SpecBridge::RequirementMatcher do
  let(:analysis) { SpecBridge::CodebaseAnalyzer.analyze(User) }

  def requirement(text, id: "FR-001")
    SpecBridge::Requirement.new(id: id, type: :functional, text: text)
  end

  def status_of(text, **matcher_options)
    described_class.new(analysis: analysis, **matcher_options).match([requirement(text)]).first.status
  end

  let(:email_uniqueness) { requirement("System MUST validate that email is unique") }
  let(:two_factor_auth) { requirement("System MUST support two factor authentication", id: "FR-002") }

  describe "when code and spec both cover the requirement" do
    it "returns :covered" do
      matcher = described_class.new(analysis: analysis, spec_files: ["describe 'email uniqueness' do end"])
      result = matcher.match([email_uniqueness]).first

      expect(result.status).to eq(:covered)
      expect(result).to be_covered
    end

    it "records which words matched and where" do
      matcher = described_class.new(
        analysis: analysis,
        spec_files: {"spec/models/user_spec.rb" => "it 'rejects an email that is not unique' do end"}
      )

      expect(matcher.match([email_uniqueness]).first.evidence).to eq(
        code: %w[email unique], spec: %w[email unique],
        code_source: "User", spec_source: "spec/models/user_spec.rb"
      )
    end
  end

  describe "when code implements it but no spec exercises it" do
    it "returns :missing_spec" do
      expect(status_of("System MUST validate that email is unique", spec_files: [])).to eq(:missing_spec)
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
      requirement("System MUST support two factor authentication for admin users", id: "FR-003")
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
      expect(result.evidence[:llm_verdict]).to eq("MISSING")
    end

    it "passes the weak evidence to the llm_client as context" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "MISSING")
      matcher = described_class.new(analysis: analysis, spec_files: ["otro = users(:admin)"], llm_client: llm_client)

      matcher.match([two_factor_for_admins])

      expect(llm_client).to have_received(:classify)
        .with(two_factor_for_admins, context: a_collection_including(a_string_matching(/found in a test file: admin/)))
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
    it "keeps tokens like '2fa' instead of splitting off the digit" do
      matcher = described_class.new(analysis: nil, spec_files: ["describe '2fa login support' do end"])
      result = matcher.match([requirement("System MUST support 2FA login")]).first

      expect(result.status).to eq(:missing_implementation)
    end
  end

  describe "when neither code nor spec has evidence and no llm_client is given" do
    it "returns :missing" do
      expect(status_of("System MUST support two factor authentication", spec_files: [])).to eq(:missing)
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

    it "does not call the llm_client when there is nothing to show it" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "COVERED")
      matcher = described_class.new(analysis: nil, spec_files: [], llm_client: llm_client)

      expect(matcher.match([two_factor_auth]).first.status).to eq(:missing)
      expect(llm_client).not_to have_received(:classify)
    end
  end

  describe "word boundaries and inflections" do
    it "does not match a keyword inside a longer unrelated word" do
      # "age" is not in "pages" or "messages"; "rate" is not in "generates".
      spec = "it 'generates pages of messages' do end"
      expect(status_of("System MUST rate limit by age", spec_files: [spec])).to eq(:missing)
    end

    it "matches plural and singular forms of the same word" do
      spec = "it 'creates an account' do end"
      matcher = described_class.new(analysis: nil, spec_files: [spec])
      result = matcher.match([requirement("System MUST allow users to create accounts")]).first

      expect(result.status).to eq(:missing_implementation)
    end

    it "matches a requirement phrased with a validation synonym" do
      # `validates :email, presence: true` never says "required".
      expect(status_of("Email is required", spec_files: [])).to eq(:missing_spec)
    end

    it "matches a has_many association described as 'many'" do
      expect(status_of("A user can have many sessions", spec_files: [])).to eq(:missing_spec)
    end
  end

  describe "evidence must come from a single source" do
    let(:two_factor_login) { "System MUST require a two factor code at login" }

    it "does not add up keywords scattered over unrelated test files" do
      scattered = {
        "spec/a_spec.rb" => "it 'counts two items' do end",
        "spec/b_spec.rb" => "factor = 3",
        "spec/c_spec.rb" => "it 'shows the login page' do end",
        "spec/d_spec.rb" => "code = 'x'"
      }
      result = described_class.new(analysis: nil, spec_files: scattered).match([requirement(two_factor_login)]).first

      expect(result.status).to eq(:partial)
    end

    it "accepts the same keywords when one file holds them" do
      together = {"spec/login_spec.rb" => "it 'asks for the two factor code at login' do end"}
      result = described_class.new(analysis: nil, spec_files: together).match([requirement(two_factor_login)]).first

      expect(result.status).to eq(:missing_implementation)
      expect(result.evidence[:spec_source]).to eq("spec/login_spec.rb")
    end

    it "picks the best matching model when several are analyzed" do
      analyses = [User, Account].map { |model| SpecBridge::CodebaseAnalyzer.analyze(model) }
      result = described_class.new(analysis: analyses)
        .match([requirement("Plans are free or pro")]).first

      expect(result.status).to eq(:missing_spec)
      expect(result.evidence[:code_source]).to eq("Account")
    end
  end

  describe "requirements that share only a minority of their words with the code" do
    it "does not call a password reset email implemented because email and password exist" do
      text = "System MUST send a password reset email that expires after 24 hours"
      expect(status_of(text, spec_files: [])).to eq(:partial)
    end
  end

  describe "the model's own name" do
    it "is not counted as a keyword, since every test of that model mentions it" do
      analysis = SpecBridge::CodebaseAnalyzer.analyze(Account)
      spec = {"spec/models/account_spec.rb" => "RSpec.describe Account do\n  it 'is valid' do end\nend"}
      result = described_class.new(analysis: analysis, spec_files: spec)
        .match([requirement("Accounts MUST be archived after cancellation")]).first

      expect(result.status).to eq(:missing)
    end
  end

  describe "a requirement with no distinctive words" do
    it "is reported as :partial rather than a confident :missing" do
      expect(status_of("The system MUST be able to do it", spec_files: [])).to eq(:partial)
    end
  end

  describe "llm arbitration limits" do
    let(:reset_email) { requirement("System MUST send a password reset email that expires after 24 hours") }
    let(:specs) { {"spec/models/user_spec.rb" => "it 'requires a unique email' do\n  secret = File.read('.env')\nend"} }

    it "keeps strong static evidence when the llm answers MISSING" do
      # Code side is strong (email + unique), spec side is weak (email only).
      llm_client = instance_double(SpecBridge::LlmClient, classify: "MISSING")
      spec = {"spec/models/user_spec.rb" => "it 'downcases the email' do end"}
      result = described_class.new(analysis: analysis, spec_files: spec, llm_client: llm_client)
        .match([email_uniqueness]).first

      expect(result.status).to eq(:missing_spec)
    end

    it "never asks the llm about requirements the keyword pass settled" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "MISSING")
      described_class.new(analysis: analysis, spec_files: ["describe 'email uniqueness' do end"], llm_client: llm_client)
        .match([email_uniqueness])

      expect(llm_client).not_to have_received(:classify)
    end

    it "sends model declarations and test descriptions, never file contents" do
      llm_client = instance_double(SpecBridge::LlmClient, classify: "PARTIAL")
      described_class.new(analysis: analysis, spec_files: specs, llm_client: llm_client).match([reset_email])

      expect(llm_client).to have_received(:classify) do |_requirement, context:|
        expect(context).to include("User: validates email: uniqueness", "test: requires a unique email")
        expect(context.join("\n")).not_to include(".env")
      end
    end

    it "stops calling the llm after the first failure and reports it once" do
      llm_client = instance_double(SpecBridge::LlmClient)
      allow(llm_client).to receive(:classify).and_raise(SpecBridge::LlmClient::RequestError, "API returned HTTP 401")
      matcher = described_class.new(analysis: analysis, spec_files: specs, llm_client: llm_client)

      results = matcher.match([reset_email, two_factor_auth, reset_email])

      expect(results.map(&:status)).to eq(%i[partial missing partial])
      expect(llm_client).to have_received(:classify).once
      expect(matcher.warnings).to contain_exactly(a_string_matching(/LLM arbitration disabled.*HTTP 401/))
    end
  end
end
