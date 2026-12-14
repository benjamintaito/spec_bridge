# frozen_string_literal: true

RSpec.describe SpecBridge::Keywords do
  def keywords(text, **options)
    described_class.extract(text, **options).values
  end

  it "drops modal verbs, articles and the verbs every requirement starts with" do
    expect(keywords("System MUST validate that the email is unique")).to eq(%w[email unique])
    expect(keywords("The system SHALL ensure users can provide an address")).to eq(%w[address])
  end

  it "keeps alphanumeric tokens such as 2fa but drops bare numbers" do
    expect(keywords("System MUST support 2FA and OAuth2 for 1000 sessions")).to eq(%w[2fa oauth2 sessions])
  end

  it "ignores the text of a NEEDS CLARIFICATION marker" do
    text = "System MUST authenticate via [NEEDS CLARIFICATION: email/password, SSO, OAuth?]"
    expect(keywords(text)).to eq(%w[authenticate])
  end

  it "ignores caller-supplied words in any inflection" do
    expect(keywords("Orders MUST keep a total", ignore: ["Order"])).to eq(%w[keep total])
  end

  it "does not repeat a word that appears in two inflections" do
    expect(keywords("An account owns accounts")).to eq(%w[account owns])
  end

  describe ".stem" do
    {
      "accounts" => "account", "addresses" => "address", "address" => "address",
      "unique" => "uniqueness", "authenticate" => "authentication", "create" => "creation",
      "created" => "creates", "shipping" => "ship", "entries" => "entry", "normalize" => "normalizing"
    }.each do |a, b|
      it "gives #{a.inspect} and #{b.inspect} the same stem" do
        expect(described_class.stem(a)).to eq(described_class.stem(b))
      end
    end

    it "keeps unrelated short words apart" do
      stems = %w[status state session page message age].map { |word| described_class.stem(word) }
      expect(stems.uniq.size).to eq(6)
    end
  end

  describe ".stems" do
    it "splits snake_case and CamelCase identifiers" do
      expect(described_class.stems("password_digest TwoFactorToken")).to include("password", "digest", "two", "factor", "token")
    end

    it "does not find a word inside a longer, unrelated one" do
      expect(described_class.stems("pages messages")).not_to include("age")
    end

    it "tolerates invalid byte sequences" do
      expect(described_class.stems("caf\xE9 email".b.force_encoding("UTF-8"))).to include("email")
    end
  end
end
