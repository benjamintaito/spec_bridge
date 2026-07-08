# frozen_string_literal: true

module SpecBridge
  MatchResult = Struct.new(:requirement, :status, :evidence, keyword_init: true) do
    STATUSES = %i[covered missing_spec missing_implementation partial missing].freeze

    def covered?
      status == :covered
    end
  end
end
