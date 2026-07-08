# frozen_string_literal: true

require_relative "requirement"

module SpecBridge
  # Parses a GitHub Spec Kit `spec.md` file and extracts its structured
  # requirements: Functional Requirements (FR-xxx) and Success Criteria (SC-xxx).
  #
  # Spec Kit's template consistently formats requirements as:
  #   - **FR-001**: System MUST allow users to create accounts
  #   - **SC-001**: Users can complete account creation in under 2 minutes
  # and marks unresolved ones with a NEEDS CLARIFICATION tag.
  class SpecMdParser
    REQUIREMENT_LINE = /^\s*-\s*\*\*(FR|SC)-(\d+)\*\*:\s*(.+)$/
    NEEDS_CLARIFICATION = /\[NEEDS CLARIFICATION/i

    def self.parse(path)
      new(File.read(path)).parse
    end

    def initialize(markdown)
      @markdown = markdown
    end

    def parse
      @markdown.each_line.filter_map do |line|
        match = REQUIREMENT_LINE.match(line)
        next unless match

        prefix, number, text = match.captures
        Requirement.new(
          id: "#{prefix}-#{number}",
          type: prefix == "FR" ? :functional : :success_criterion,
          text: text.strip,
          needs_clarification: NEEDS_CLARIFICATION.match?(text)
        )
      end
    end
  end
end
