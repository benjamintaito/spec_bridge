# frozen_string_literal: true

require_relative "requirement"

module SpecBridge
  # Parses a GitHub Spec Kit `spec.md` file and extracts its structured
  # requirements: Functional Requirements (FR-xxx) and Success Criteria (SC-xxx).
  #
  # Spec Kit's template formats requirements as:
  #   - **FR-001**: System MUST allow users to create accounts
  #   - **SC-001**: Users can complete account creation in under 2 minutes
  # and marks unresolved ones with a NEEDS CLARIFICATION tag.
  #
  # Specs written or edited by an agent drift from that template, so the
  # parser also accepts the common variants: `*`/`+`/numbered bullets, the
  # colon inside the bold markers (`**FR-001:**`), no bold at all, a dash
  # instead of a colon, task-list checkboxes, lettered ids (`FR-001a`) and
  # requirement text wrapped over several indented lines. HTML comments and
  # fenced code blocks are ignored, so template instructions and examples
  # are never read as requirements.
  class SpecMdParser
    REQUIREMENT_LINE = /
      \A\s*
      (?:[-*+]|\d+[.)])\s+           # list marker
      (?:\[[\sxX]\]\s+)?             # optional task-list checkbox
      (?:\*\*|__)?                   # optional bold
      (?<prefix>FR|SC)-(?<number>\d+[a-z]?)
      (?::?(?:\*\*|__))?             # closing bold, colon inside or outside
      \s*(?::|-|–|—)?\s*
      (?<text>.*)
      \z
    /x
    LIST_ITEM = /\A\s*(?:[-*+]|\d+[.)])\s+/
    CONTINUATION = /\A\s{2,}\S/
    NEEDS_CLARIFICATION = /\[NEEDS CLARIFICATION/i
    HTML_COMMENT = /<!--.*?-->/m
    FENCED_BLOCK = /^[ \t]*(```|~~~).*?^[ \t]*\1[ \t]*$/m

    def self.parse(path)
      new(read(path)).parse
    end

    def self.read(path)
      File.read(path, encoding: "bom|utf-8").scrub
    rescue SystemCallError => e
      raise Error, "Cannot read spec.md at #{path}: #{e.message}"
    end

    def initialize(markdown)
      @markdown = markdown.to_s.dup.force_encoding(Encoding::UTF_8).scrub
    end

    def parse
      current = nil
      requirements = []

      content_lines.each do |line|
        if (match = REQUIREMENT_LINE.match(line))
          current = {prefix: match[:prefix], number: match[:number], text: [match[:text]]}
          requirements << current
        elsif current && CONTINUATION.match?(line) && !LIST_ITEM.match?(line)
          current[:text] << line
        else
          current = nil
        end
      end

      requirements.map { |raw| build(raw) }
    end

    # Ids that appear more than once in the document, in order of appearance.
    def duplicate_ids
      parse.map(&:id).tally.select { |_, count| count > 1 }.keys
    end

    private

    def content_lines
      @markdown.gsub(HTML_COMMENT, "").gsub(FENCED_BLOCK, "").lines(chomp: true)
    end

    def build(raw)
      text = raw[:text].map(&:strip).reject(&:empty?).join(" ")
      Requirement.new(
        id: "#{raw[:prefix]}-#{raw[:number]}",
        type: (raw[:prefix] == "FR") ? :functional : :success_criterion,
        text: text,
        needs_clarification: NEEDS_CLARIFICATION.match?(text)
      )
    end
  end
end
