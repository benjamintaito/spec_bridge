# frozen_string_literal: true

require "active_record"
require_relative "model_analysis"

module SpecBridge
  # Uses ActiveRecord reflection to extract what a model actually declares:
  # validations, associations, callbacks, enums and attribute names. No
  # parsing of source files — this reads the live class, so it reflects the
  # model as Ruby understands it (including concerns and inherited
  # declarations).
  class CodebaseAnalyzer
    # `validate` holds `validate :method` callbacks; `validation` holds
    # before_validation/after_validation. They are different chains.
    CALLBACK_CHAINS = %i[validation validate save create update destroy commit rollback touch].freeze
    FRAMEWORK_GEMS = %w[activerecord activemodel activesupport activestorage actiontext railties].freeze
    TIMESTAMP_ATTRIBUTES = %w[created_at updated_at created_on updated_on].freeze

    def self.analyze(model_class)
      new(model_class).analyze
    end

    def initialize(model_class)
      unless model_class.is_a?(Class) && model_class < ActiveRecord::Base
        raise Error, "#{model_class.inspect} is not an ActiveRecord model"
      end

      @model_class = model_class
    end

    def analyze
      ModelAnalysis.new(
        model_class: @model_class,
        validations: extract_validations,
        associations: extract_associations,
        callbacks: extract_callbacks,
        enums: extract_enums,
        attributes: extract_attributes
      )
    end

    private

    # `validates_with SomeValidator` registers a validator that is not tied
    # to any attribute (and has no #attributes method at all).
    def extract_validations
      @model_class.validators.flat_map do |validator|
        attributes = validator.respond_to?(:attributes) ? validator.attributes : [nil]
        attributes.map do |attribute|
          {
            attribute: attribute,
            kind: validator.kind,
            options: validator.options.except(:attributes)
          }
        end
      end
    end

    def extract_associations
      @model_class.reflect_on_all_associations.map do |reflection|
        {
          name: reflection.name,
          macro: reflection.macro,
          # A polymorphic belongs_to has no single target class.
          class_name: reflection.polymorphic? ? nil : reflection.class_name,
          through: reflection.options[:through],
          polymorphic: reflection.polymorphic? || !reflection.options[:as].nil?
        }
      end
    end

    # Kept: named methods the application defined (`before_save :foo`,
    # `validate :bar`) and callback objects (`before_save Auditor.new`).
    # Dropped: procs, which have no name to match; validator instances,
    # which extract_validations already covers; and the methods Rails
    # registers on its own for autosave, encryption or normalization.
    def extract_callbacks
      CALLBACK_CHAINS.flat_map do |chain|
        chain_method = :"_#{chain}_callbacks"
        next [] unless @model_class.respond_to?(chain_method)

        @model_class.public_send(chain_method).filter_map do |callback|
          name = callback_name(callback.filter)
          {chain: chain, filter: name, callback_type: callback.kind} if name
        end
      end.uniq
    end

    def callback_name(filter)
      case filter
      when Symbol then filter.to_s unless framework_method?(filter)
      when Proc, ActiveModel::Validator then nil
      when Module then filter.name
      else filter.class.name
      end
    end

    def framework_method?(name)
      path = @model_class.instance_method(name).source_location&.first
      !path.nil? && framework_paths.any? { |prefix| path.start_with?(prefix) }
    rescue NameError
      false
    end

    def framework_paths
      @framework_paths ||= FRAMEWORK_GEMS.filter_map do |gem_name|
        spec = Gem.loaded_specs[gem_name]
        File.join(spec.full_gem_path, "") if spec
      end
    end

    def extract_enums
      @model_class.defined_enums.map do |name, mapping|
        {name: name.to_sym, values: mapping.keys.map(&:to_s)}
      end
    end

    # Column names need a database connection and an existing table. A model
    # that has neither (abstract class, pending migration, no database in CI)
    # is still worth analyzing for everything else. The primary key and the
    # timestamps are on every table, so they say nothing about a requirement.
    def extract_attributes
      return [] if @model_class.abstract_class?

      @model_class.attribute_names.map(&:to_s) - [@model_class.primary_key.to_s, *TIMESTAMP_ATTRIBUTES]
    rescue ActiveRecord::ActiveRecordError, RuntimeError
      []
    end
  end
end
