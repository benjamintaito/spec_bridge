# frozen_string_literal: true

module SpecBridge
  # The verdict for one requirement.
  #
  # `evidence` records why: `:code` and `:spec` list the requirement words
  # that were found, `:code_source` and `:spec_source` say where (a model
  # name, a test file path), and `:llm_verdict` holds the raw answer when the
  # optional LLM was consulted.
  MatchResult = Struct.new(:requirement, :status, :evidence)

  class MatchResult
    STATUSES = %i[covered missing_spec missing_implementation partial missing].freeze

    def covered?
      status == :covered
    end
  end
end
