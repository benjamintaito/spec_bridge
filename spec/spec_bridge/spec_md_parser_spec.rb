# frozen_string_literal: true

require "tempfile"

RSpec.describe SpecBridge::SpecMdParser do
  let(:fixture_path) { File.join(__dir__, "..", "fixtures", "sample_spec.md") }
  let(:requirements) { described_class.parse(fixture_path) }

  def parse(markdown)
    described_class.new(markdown).parse
  end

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
    expect(parse("# Feature Specification: Empty\n\nNo requirements here.\n")).to eq([])
  end

  # spec/fixtures/spec_kit_template.md is an unmodified copy of
  # templates/spec-template.md from github.com/github/spec-kit (MIT).
  describe "the upstream Spec Kit template" do
    let(:requirements) { described_class.parse(File.join(__dir__, "..", "fixtures", "spec_kit_template.md")) }

    it "yields every FR and SC line and nothing else" do
      expect(requirements.map(&:id)).to eq(
        %w[FR-001 FR-002 FR-003 FR-004 FR-005 FR-006 FR-007 SC-001 SC-002 SC-003 SC-004]
      )
    end

    it "flags the two example requirements that need clarification" do
      expect(requirements.select(&:needs_clarification).map(&:id)).to eq(%w[FR-006 FR-007])
    end
  end

  describe "formatting variants" do
    {
      "colon inside the bold markers" => "- **FR-001:** Users MUST log in",
      "no bold" => "- FR-001: Users MUST log in",
      "asterisk bullet" => "* **FR-001**: Users MUST log in",
      "numbered list" => "1. **FR-001**: Users MUST log in",
      "dash separator" => "- **FR-001** - Users MUST log in",
      "underscore bold" => "- __FR-001__: Users MUST log in",
      "task-list checkbox" => "- [x] **FR-001**: Users MUST log in",
      "indented bullet" => "  - **FR-001**: Users MUST log in",
      "Windows line endings" => "- **FR-001**: Users MUST log in\r\n"
    }.each do |name, line|
      it "parses a requirement written with #{name}" do
        expect(parse(line).map { |r| [r.id, r.text] }).to eq([["FR-001", "Users MUST log in"]])
      end
    end

    it "keeps a letter suffix in the id" do
      expect(parse("- **FR-001a**: Users MUST log in").first.id).to eq("FR-001a")
    end

    it "does not treat a mention in prose as a requirement" do
      expect(parse("FR-001 was dropped.\n\nSee **FR-002**: it replaces it.\n")).to eq([])
    end
  end

  describe "multi-line requirements" do
    it "joins indented continuation lines into the text" do
      markdown = <<~MD
        - **FR-001**: System MUST lock the account
          after five failed attempts [NEEDS CLARIFICATION:
          for how long?]
        - **FR-002**: Next one
      MD

      first, second = parse(markdown)
      expect(first.text).to eq("System MUST lock the account after five failed attempts [NEEDS CLARIFICATION: for how long?]")
      expect(first.needs_clarification).to be true
      expect(second.text).to eq("Next one")
    end

    it "does not absorb nested bullets or the following paragraph" do
      markdown = <<~MD
        - **FR-001**: System MUST send a receipt
          - by email
          - by SMS

        Unrelated paragraph.
      MD

      expect(parse(markdown).map(&:text)).to eq(["System MUST send a receipt"])
    end
  end

  describe "content that only looks like requirements" do
    it "ignores HTML comments" do
      markdown = "<!--\n- **FR-900**: template example\n-->\n- **FR-001**: Real one\n"
      expect(parse(markdown).map(&:id)).to eq(%w[FR-001])
    end

    it "ignores fenced code blocks" do
      markdown = "```markdown\n- **FR-900**: example\n```\n\n- **FR-001**: Real one\n"
      expect(parse(markdown).map(&:id)).to eq(%w[FR-001])
    end
  end

  describe "#duplicate_ids" do
    it "lists ids used more than once" do
      parser = described_class.new("- **FR-001**: One\n- **FR-002**: Two\n- **FR-001**: Again\n")
      expect(parser.duplicate_ids).to eq(%w[FR-001])
    end
  end

  describe ".parse with awkward files" do
    def write(content)
      file = Tempfile.new(["spec", ".md"])
      file.binmode
      file.write(content)
      file.close
      file.path
    end

    it "reads UTF-8 text regardless of the default external encoding" do
      path = write("﻿- **FR-001**: El sistema MUST validar la contraseña\n")
      original = Encoding.default_external
      begin
        Encoding.default_external = Encoding::US_ASCII
        expect(described_class.parse(path).first.text).to eq("El sistema MUST validar la contraseña")
      ensure
        Encoding.default_external = original
      end
    end

    it "survives invalid byte sequences" do
      path = write("- **FR-001**: Caf\xE9 MUST open\n".b)
      expect(described_class.parse(path).map(&:id)).to eq(%w[FR-001])
    end

    it "raises SpecBridge::Error when the file does not exist" do
      expect { described_class.parse("/nonexistent/spec.md") }
        .to raise_error(SpecBridge::Error, /Cannot read spec.md/)
    end
  end
end
