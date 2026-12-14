# frozen_string_literal: true

require_relative "keywords"
require_relative "match_result"

module SpecBridge
  # Cross-references parsed requirements against one or more ModelAnalysis
  # results and the contents of existing test files, using keyword overlap
  # as the deterministic first pass.
  #
  # Evidence strength matters. A requirement about "admin 2FA" that shares
  # only the word "admin" with a test file (a `users(:admin)` fixture, say)
  # is not the same kind of signal as most of its distinctive words lining up
  # in one place. So:
  #
  # * evidence is counted per source — one model, one test file — never
  #   pooled across files, because two unrelated files that each mention one
  #   word prove nothing;
  # * it is :strong only when more than half of the requirement's keywords
  #   (and at least two) are found in the same source;
  # * anything less is :weak, and a weak match is never reported as a
  #   confident verdict. It is handed to the optional llm_client, or
  #   surfaced as :partial for manual review.
  class RequirementMatcher
    Source = Struct.new(:label, :text, :stems)

    MAX_TEST_TITLES = 40
    TEST_TITLE = /^\s*(?:it|specify|example|describe|context|feature|scenario|test|should)[\s(]+(["'])(.+?)\1/

    # Problems that did not stop the run but that the user should see, such
    # as a failed LLM request.
    attr_reader :warnings

    # analysis:   a ModelAnalysis, or an Array of them
    # spec_files: a Hash of path => file contents, or an Array of contents
    def initialize(analysis: nil, spec_files: [], llm_client: nil)
      @analyses = analysis.is_a?(Array) ? analysis : [analysis].compact
      @code_sources = @analyses.map { |a| source(a.model_name, a.searchable_text) }
      @spec_sources = spec_files.map { |path, text| text ? source(path.to_s, text) : source(nil, path) }
      @ignored_words = @analyses.flat_map { |a| Keywords.words(a.model_name) }
      @llm_client = llm_client
      @warnings = []
    end

    def match(requirements)
      requirements.map { |requirement| match_one(requirement) }
    end

    private

    def source(label, text)
      Source.new(label: label, text: text, stems: Keywords.stems(text))
    end

    def match_one(requirement)
      keywords = Keywords.extract(requirement.text, ignore: @ignored_words)
      code_source, code_matches = best_match(keywords, @code_sources)
      spec_source, spec_matches = best_match(keywords, @spec_sources)
      evidence = {
        code: keywords.values_at(*code_matches), spec: keywords.values_at(*spec_matches),
        code_source: code_source&.label, spec_source: spec_source&.label
      }
      strengths = [strength(keywords, code_matches), strength(keywords, spec_matches)]

      MatchResult.new(
        requirement: requirement,
        status: resolve_status(requirement, keywords, strengths, evidence),
        evidence: evidence
      )
    end

    # The single source sharing the most keywords with the requirement.
    def best_match(keywords, sources)
      best = sources.map { |source| [source, keywords.keys.select { |stem| source.stems.include?(stem) }] }
        .max_by { |_, matches| matches.size }
      best&.last&.any? ? best : [nil, []]
    end

    def strength(keywords, matches)
      return :none if matches.empty?
      return :strong if keywords.size == 1

      (matches.size >= 2 && matches.size > keywords.size / 2.0) ? :strong : :weak
    end

    def resolve_status(requirement, keywords, strengths, evidence)
      # Nothing but generic words ("System MUST be usable"): there is nothing
      # to look for, so there is nothing to conclude either.
      return :partial if keywords.empty?

      case strengths
      in [:strong, :strong] then :covered
      in [:strong, :none] then :missing_spec
      in [:none, :strong] then :missing_implementation
      in [:none, :none] then arbitrate(requirement, keywords, evidence, fallback: :missing, floor: :missing)
      else
        arbitrate(requirement, keywords, evidence, fallback: :partial, floor: floor_for(strengths))
      end
    end

    # What a MISSING answer from the LLM may lower an ambiguous verdict to.
    # Strong static evidence on one side is kept no matter what it says.
    def floor_for(strengths)
      case strengths
      in [:strong, _] then :missing_spec
      in [_, :strong] then :missing_implementation
      else :missing
      end
    end

    # The LLM only ever chooses between "needs review" and the floor. It
    # cannot produce :covered, and if the call fails the deterministic
    # verdict stands — an API error must not turn an ambiguous requirement
    # into a confident-looking :missing.
    def arbitrate(requirement, keywords, evidence, fallback:, floor:)
      return fallback unless @llm_client

      context = llm_context(keywords, evidence)
      return fallback if context.empty?

      verdict = @llm_client.classify(requirement, context: context)
      evidence[:llm_verdict] = verdict
      (verdict == "MISSING") ? floor : :partial
    rescue => e
      disable_llm(e)
      fallback
    end

    # One failure (bad key, no network, rate limit) would most likely repeat
    # for every remaining requirement, each waiting for its own timeout.
    def disable_llm(error)
      @llm_client = nil
      @warnings << "LLM arbitration disabled after an error (#{error.class.name.split("::").last}: " \
                   "#{error.message.to_s[0, 200]}). Remaining verdicts come from keyword matching only."
    end

    # Declarations and test descriptions only — never file contents.
    def llm_context(keywords, evidence)
      context = @analyses.flat_map do |analysis|
        analysis.declarations.map { |line| "#{analysis.model_name}: #{line}" }
      end
      context.concat(test_titles(keywords).map { |title| "test: #{title}" })
      context << "Requirement words found in the model: #{evidence[:code].join(", ")}" if evidence[:code].any?
      context << "Requirement words found in a test file: #{evidence[:spec].join(", ")}" if evidence[:spec].any?
      context
    end

    # Descriptions of existing tests, the ones sharing words with the
    # requirement first.
    def test_titles(keywords)
      titles = @spec_sources.flat_map { |source| source.text.scan(TEST_TITLE).map(&:last) }.uniq
      titles.sort_by.with_index { |title, index| [-(Keywords.stems(title) & keywords.keys).size, index] }
        .first(MAX_TEST_TITLES)
    end
  end
end
