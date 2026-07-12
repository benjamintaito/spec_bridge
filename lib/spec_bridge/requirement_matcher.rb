# frozen_string_literal: true

require_relative "match_result"

module SpecBridge
  # Cross-references parsed requirements against a CodebaseAnalyzer::ModelAnalysis
  # and the contents of existing spec files, using keyword overlap as the
  # deterministic first pass.
  #
  # Evidence strength matters: a single generic keyword match (e.g. a
  # requirement about "admin 2FA" matching a test file only because it
  # happens to reference a `users(:admin)` fixture) is not the same kind of
  # signal as multiple distinctive keywords lining up. Weak matches are never
  # reported as a confident verdict — they're either handed to an optional
  # llm_client to disambiguate, or surfaced as :partial for manual review.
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
      code_matches = find_matches(keywords, code_haystacks)
      spec_matches = find_matches(keywords, @spec_files)

      MatchResult.new(
        requirement: requirement,
        status: resolve_status(requirement, keywords, code_matches, spec_matches),
        evidence: {code: code_matches, spec: spec_matches}
      )
    end

    def resolve_status(requirement, keywords, code_matches, spec_matches)
      code_strength = strength(keywords, code_matches)
      spec_strength = strength(keywords, spec_matches)

      case [code_strength, spec_strength]
      in [:strong, :strong] then :covered
      in [:strong, :none] then :missing_spec
      in [:none, :strong] then :missing_implementation
      in [:none, :none] then no_evidence_status(requirement)
      else ambiguous_status(requirement, code_matches, spec_matches) # any :weak involved
      end
    end

    # A single matched keyword out of several is too easy to hit by
    # coincidence (a fixture name, an unrelated mention). Only trust it when
    # it's the only keyword the requirement had to offer in the first place.
    def strength(keywords, matches)
      return :none if matches.empty?
      return :weak if matches.size == 1 && keywords.size > 1

      :strong
    end

    def no_evidence_status(requirement)
      @llm_client ? status_from_llm(requirement, context: [], fallback: :missing) : :missing
    end

    def ambiguous_status(requirement, code_matches, spec_matches)
      return :partial unless @llm_client

      context = []
      context << "Code keywords matched: #{code_matches.join(", ")}" if code_matches.any?
      context << "Spec keywords matched: #{spec_matches.join(", ")}" if spec_matches.any?
      status_from_llm(requirement, context: context, fallback: :partial)
    end

    # If the LLM call fails for any reason, fall back to whatever the
    # deterministic pass would have said — never let an API error downgrade
    # an ambiguous verdict into a confident-looking :missing.
    def status_from_llm(requirement, context:, fallback:)
      case @llm_client.classify(requirement, context: context)
      when "COVERED", "PARTIAL"
        :partial
      else
        :missing
      end
    rescue StandardError
      fallback
    end

    # Alphanumeric so tokens like "2fa" or "oauth2" survive; bare numbers
    # ("under 2 minutes") still fall to the minimum-length filter.
    def extract_keywords(text)
      text.downcase
        .gsub(/\[needs clarification.*?\]/i, "")
        .scan(/[a-z0-9]+/)
        .reject { |word| STOPWORDS.include?(word) || word.length < 3 }
        .uniq
    end

    def code_haystacks
      @analysis ? [@analysis.searchable_text] : []
    end

    def find_matches(keywords, texts)
      texts.flat_map do |text|
        downcased = text.downcase
        keywords.select { |keyword| downcased.include?(keyword) }
      end.uniq
    end
  end
end
