# frozen_string_literal: true

module SpecBridge
  ModelAnalysis = Struct.new(:model_class, :validations, :associations, :callbacks, keyword_init: true) do
    def searchable_text
      entries = validations.map { |v| "#{v[:attribute]} #{v[:kind]}" } +
                associations.map { |a| "#{a[:name]} #{a[:macro]}" } +
                callbacks.map { |c| c[:filter] }
      entries.join(" ").downcase
    end
  end
end
