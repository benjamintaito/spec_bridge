# frozen_string_literal: true

module SpecBridge
  class ReportGenerator
    ICONS = {
      covered: "✓",
      missing_spec: "⚠",
      missing_implementation: "✗",
      partial: "⚠",
      missing: "✗"
    }.freeze

    DETAILS = {
      covered: "implemented and covered by a spec",
      missing_spec: "implemented, but no spec exercises it",
      missing_implementation: "referenced in a spec, but no implementation found",
      partial: "unclear from static analysis — needs manual review",
      missing: "not implemented and not tested"
    }.freeze

    LABELS = {
      covered: "covered",
      missing_spec: "missing spec",
      missing_implementation: "missing implementation",
      partial: "to review",
      missing: "missing"
    }.freeze

    LLM_NOTES = {
      "COVERED" => "LLM: looks covered, but static analysis could not confirm it",
      "PARTIAL" => "LLM: some evidence, not conclusive",
      "MISSING" => "LLM: found nothing related"
    }.freeze

    def initialize(match_results)
      @match_results = match_results
    end

    def render
      return "No requirements found in spec.md.\n" if @match_results.empty?

      "#{@match_results.map { |result| render_result(result) }.join("\n\n")}\n\n#{render_summary}\n"
    end

    private

    def render_result(result)
      icon = ICONS.fetch(result.status, "?")
      detail = DETAILS.fetch(result.status, "unknown status")
      lines = ["#{icon} #{result.requirement.id}: \"#{result.requirement.text}\"", "  -> #{detail}"]
      lines.concat(evidence_lines(result.evidence || {}))
      if result.requirement.needs_clarification
        lines << "  -> still marked [NEEDS CLARIFICATION] in spec.md — resolve it there first"
      end
      lines.join("\n")
    end

    def evidence_lines(evidence)
      [
        evidence_line("code", evidence[:code], evidence[:code_source]),
        evidence_line("spec", evidence[:spec], evidence[:spec_source]),
        LLM_NOTES[evidence[:llm_verdict]] && "     #{LLM_NOTES[evidence[:llm_verdict]]}"
      ].compact
    end

    def evidence_line(side, words, source)
      return if words.nil? || words.empty?

      "     #{side}: #{[source, "(#{words.join(", ")})"].compact.join(" ")}"
    end

    def render_summary
      total = @match_results.size
      covered = @match_results.count(&:covered?)
      counts = @match_results.map(&:status).tally
      breakdown = LABELS.filter_map { |status, label| "#{counts[status]} #{label}" if counts[status] }

      "Summary: #{covered}/#{total} requirements fully covered.\n         #{breakdown.join(", ")}."
    end
  end
end
