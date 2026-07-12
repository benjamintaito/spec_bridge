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
      lines = "#{icon} #{result.requirement.id}: \"#{result.requirement.text}\"\n  -> #{detail}"
      if result.requirement.needs_clarification
        lines += "\n  -> still marked [NEEDS CLARIFICATION] in spec.md — resolve it there first"
      end
      lines
    end

    def render_summary
      total = @match_results.size
      covered = @match_results.count(&:covered?)
      "Summary: #{covered}/#{total} requirements fully covered."
    end
  end
end
