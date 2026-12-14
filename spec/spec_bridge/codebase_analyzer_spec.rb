# frozen_string_literal: true

RSpec.describe SpecBridge::CodebaseAnalyzer do
  let(:analysis) { described_class.analyze(User) }
  let(:account) { described_class.analyze(Account) }

  def filters(analysis)
    analysis.callbacks.map { |c| c[:filter] }
  end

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
      a_hash_including(name: :sessions, macro: :has_many, class_name: "Session")
    )
  end

  it "extracts save callbacks" do
    expect(analysis.callbacks).to include(
      a_hash_including(chain: :save, filter: "normalize_email", callback_type: :before)
    )
  end

  it "does not leak another model's custom callbacks onto an unrelated model" do
    expect(filters(described_class.analyze(Session))).not_to include("normalize_email")
  end

  it "lists attribute names without the primary key or timestamps" do
    expect(analysis.attributes).to eq(%w[email password_digest active])
    expect(account.attributes).to include("name", "plan").and exclude("id", "created_at", "updated_at")
  end

  it "rejects anything that is not an ActiveRecord model" do
    expect { described_class.analyze(String) }.to raise_error(SpecBridge::Error, /not an ActiveRecord model/)
    expect { described_class.analyze("User") }.to raise_error(SpecBridge::Error, /not an ActiveRecord model/)
  end

  describe "callbacks" do
    it "only reports methods the application defined, not the ones Rails registers" do
      # has_many alone makes Rails add autosave_associated_records_for_*,
      # validate_associated_records_for_* and around_save_collection_association.
      expect(filters(analysis)).to eq(%w[normalize_email])
      expect(filters(account)).to all(satisfy { |name| !name.include?("associat") })
    end

    it "includes before_validation callbacks" do
      expect(account.callbacks).to include({chain: :validation, filter: "strip_name", callback_type: :before})
    end

    it "includes custom `validate :method` callbacks" do
      expect(account.callbacks).to include(a_hash_including(chain: :validate, filter: "name_has_no_spaces"))
    end

    it "includes after_commit callbacks" do
      expect(account.callbacks).to include({chain: :commit, filter: "notify_owner", callback_type: :after})
    end

    it "names callback objects by their class and skips blocks" do
      destroy = account.callbacks.select { |c| c[:chain] == :destroy }
      expect(destroy).to eq([{chain: :destroy, filter: "AuditLogger", callback_type: :before}])
      expect(account.callbacks.select { |c| c[:chain] == :save }).to eq([])
    end
  end

  describe "validations" do
    it "handles validates_with, which has no attributes" do
      expect(account.validations).to include(a_hash_including(attribute: nil, kind: :reserved_name))
    end

    it "keeps conditional validations" do
      presence = account.validations.find { |v| v[:kind] == :presence }
      expect(presence).to include(attribute: :name)
      expect(presence[:options]).to include(if: :persisted?)
    end

    it "includes validations inherited through STI" do
      kinds = described_class.analyze(TeamAccount).validations.map { |v| v[:kind] }
      expect(kinds).to include(:presence, :length, :reserved_name)
    end
  end

  describe "associations" do
    it "describes polymorphic and through associations without loading a target class" do
      expect(account.associations).to include(
        {name: :owner, macro: :belongs_to, class_name: nil, through: nil, polymorphic: true},
        {name: :users, macro: :has_many, class_name: "User", through: :memberships, polymorphic: false}
      )
    end
  end

  describe "enums" do
    it "extracts enum names and values" do
      expect(account.enums).to eq([{name: :plan, values: %w[free pro]}])
    end
  end

  describe "models without a usable table" do
    it "analyzes an abstract class" do
      expect(described_class.analyze(ApplicationRecord).attributes).to eq([])
    end

    it "analyzes a model whose table does not exist" do
      ghost = described_class.analyze(Ghost)
      expect(ghost.attributes).to eq([])
      expect(ghost.validations).to eq([])
    end
  end
end

RSpec.describe SpecBridge::ModelAnalysis do
  let(:analysis) { SpecBridge::CodebaseAnalyzer.analyze(Account) }

  it "describes each declaration on one line" do
    expect(analysis.declarations).to include(
      "validates name: presence",
      "validates_with reserved_name",
      "belongs_to owner (polymorphic)",
      "has_many users through memberships",
      "before_validation strip_name",
      "enum plan: free, pro"
    )
    expect(SpecBridge::CodebaseAnalyzer.analyze(User).declarations).to include(
      "validates password_digest: length minimum 8",
      "attributes: email, password_digest, active"
    )
  end

  it "builds searchable text from names, not from DSL words" do
    text = SpecBridge::CodebaseAnalyzer.analyze(User).searchable_text
    expect(text).to include("email", "uniqueness", "unique", "minimum", "sessions", "normalize_email")
    expect(text).not_to match(/validates|attributes|has_many/)
  end

  it "defaults every collection to empty" do
    expect(described_class.new(model_class: User).declarations).to eq([])
  end
end
