# frozen_string_literal: true

module SpecBridge
  Requirement = Struct.new(:id, :type, :text, :needs_clarification, keyword_init: true) do
    def functional?
      type == :functional
    end

    def success_criterion?
      type == :success_criterion
    end
  end
end
