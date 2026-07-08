# frozen_string_literal: true

require_relative "match_result"

module SpecBridge
  # Cross-references parsed requirements against a CodebaseAnalyzer::ModelAnalysis
  # and the contents of existing spec files, using keyword overlap as the
  # deterministic first pass. An optional llm_client is only consulted when
  # that first pass finds no evidence at all — see LlmClient.
  class RequirementMatcher
    STOPWORDS = %w[
      system must users user be able to via the a an and or of for in on
      that this with their they can when using into from not
    ].freeze

    def initialize(analysis: nil, spec_files: [], llm_client: nil)
      @analysis = analysis
      @spec_files = spec_files
      @llm_client = llm_client
    end

    def match(requirements)
      requirements.map { |requirement| match_one(requirement) }
    end

    private

    def match_one(requirement)
      keywords = extract_keywords(requirement.text)
      code_evidence = find_code_evidence(keywords)
      spec_evidence = find_spec_evidence(keywords)

      MatchResult.new(
        requirement: requirement,
        status: resolve_status(requirement, code_evidence, spec_evidence),
        evidence: {code: code_evidence, spec: spec_evidence}
      )
    end

    def resolve_status(requirement, code_evidence, spec_evidence)
      if code_evidence.any? && spec_evidence.any?
        :covered
      elsif code_evidence.any?
        :missing_spec
      elsif spec_evidence.any?
        :missing_implementation
      elsif @llm_client
        status_from_llm(requirement)
      else
        :missing
      end
    end

    def status_from_llm(requirement)
      case @llm_client.classify(requirement, context: [])
      when "COVERED", "PARTIAL"
        :partial
      else
        :missing
      end
    rescue StandardError
      :missing
    end

    def extract_keywords(text)
      text.downcase
        .gsub(/\[needs clarification.*?\]/i, "")
        .scan(/[a-z]+/)
        .reject { |word| STOPWORDS.include?(word) || word.length < 3 }
        .uniq
    end

    def find_code_evidence(keywords)
      return [] unless @analysis

      haystack = @analysis.searchable_text
      keywords.select { |keyword| haystack.include?(keyword) }
    end

    def find_spec_evidence(keywords)
      @spec_files.flat_map do |content|
        text = content.downcase
        keywords.select { |keyword| text.include?(keyword) }
      end.uniq
    end
  end
end
