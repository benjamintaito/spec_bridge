# frozen_string_literal: true

require "active_record"
require_relative "model_analysis"

module SpecBridge
  # Uses ActiveRecord reflection to extract what a model actually declares:
  # validations, associations, and callbacks. No parsing of source files —
  # this reads the live class, so it reflects the model as Ruby understands it.
  class CodebaseAnalyzer
    CALLBACK_CHAINS = %i[save create update destroy validate].freeze

    def self.analyze(model_class)
      new(model_class).analyze
    end

    def initialize(model_class)
      @model_class = model_class
    end

    def analyze
      ModelAnalysis.new(
        model_class: @model_class,
        validations: extract_validations,
        associations: extract_associations,
        callbacks: extract_callbacks
      )
    end

    private

    def extract_validations
      @model_class.validators.flat_map do |validator|
        validator.attributes.map do |attribute|
          {
            attribute: attribute,
            kind: validator.kind,
            options: validator.options.reject { |k, _| k == :attributes }
          }
        end
      end
    end

    def extract_associations
      @model_class.reflect_on_all_associations.map do |reflection|
        {
          name: reflection.name,
          macro: reflection.macro,
          class_name: reflection.class_name
        }
      end
    end

    # Only Symbol filters are kept — those are named methods (custom
    # `before_save :foo` / `validate :bar` callbacks), which is what a spec.md
    # requirement could plausibly reference. Proc filters and Validator
    # instances are Rails/gem internals (association autosave, `validates`
    # under the hood) with no stable, matchable name, and validators are
    # already captured by extract_validations, so they'd just be noise here.
    def extract_callbacks
      CALLBACK_CHAINS.flat_map do |kind|
        chain_method = :"_#{kind}_callbacks"
        next [] unless @model_class.respond_to?(chain_method)

        @model_class.public_send(chain_method).filter_map do |callback|
          next unless callback.filter.is_a?(Symbol)

          {chain: kind, filter: callback.filter.to_s, callback_type: callback.kind}
        end
      end
    end
  end
end
