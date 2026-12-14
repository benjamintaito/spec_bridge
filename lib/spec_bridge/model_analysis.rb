# frozen_string_literal: true

module SpecBridge
  # What CodebaseAnalyzer found on one model. Every entry is a plain Hash so
  # the result can be inspected, serialized or built by hand in tests.
  ModelAnalysis = Struct.new(
    :model_class, :validations, :associations, :callbacks, :enums, :attributes
  )

  class ModelAnalysis
    # Words a requirement tends to use for a validation that the declaration
    # itself never spells out ("email is required" vs `presence: true`).
    VALIDATION_SYNONYMS = {
      presence: %w[required mandatory blank],
      uniqueness: %w[unique duplicate],
      length: %w[characters long],
      numericality: %w[number numeric],
      format: %w[format]
    }.freeze

    # Validator options that describe the rule itself. Options such as `if`,
    # `on` or `message` say when or how it is reported, not what it checks.
    RULE_OPTIONS = %i[
      minimum maximum is in within greater_than greater_than_or_equal_to
      less_than less_than_or_equal_to equal_to other_than only_integer odd even
      case_sensitive scope
    ].freeze

    TO_MANY_MACROS = %i[has_many has_and_belongs_to_many].freeze

    def initialize(model_class:, validations: [], associations: [], callbacks: [], enums: [], attributes: [])
      super
    end

    def model_name
      model_class.respond_to?(:name) ? model_class.name.to_s : model_class.to_s
    end

    # One human-readable line per declaration, e.g. "validates email: uniqueness".
    # This is everything the optional LLM is shown about the model.
    def declarations
      validations.map { |v| validation_line(v) } +
        associations.map { |a| association_line(a) } +
        callbacks.map { |c| "#{c[:callback_type]}_#{c[:chain]} #{c[:filter]}" } +
        enums.map { |e| "enum #{e[:name]}: #{e[:values].join(", ")}" } +
        (attributes.empty? ? [] : ["attributes: #{attributes.join(", ")}"])
    end

    # The text requirement keywords are matched against: the names the model
    # declares, without the DSL words around them (`validates`, `has_one`...),
    # which would otherwise match requirements by accident.
    def searchable_text
      (validation_terms + association_terms + callbacks.map { |c| c[:filter] } +
        enums.flat_map { |e| [e[:name], *e[:values]] } + attributes).join(" ").downcase
    end

    private

    def validation_terms
      validations.flat_map do |validation|
        [validation[:attribute], validation[:kind], *rule_option_keys(validation),
          *VALIDATION_SYNONYMS.fetch(validation[:kind], [])]
      end.compact
    end

    def association_terms
      associations.flat_map do |association|
        [association[:name], association[:class_name], association[:through],
          (TO_MANY_MACROS.include?(association[:macro]) ? "many multiple" : nil)]
      end.compact
    end

    def validation_line(validation)
      rule = [validation[:kind], *rule_options(validation)].join(" ")
      validation[:attribute] ? "validates #{validation[:attribute]}: #{rule}" : "validates_with #{rule}"
    end

    def rule_option_keys(validation)
      (validation[:options] || {}).keys & RULE_OPTIONS
    end

    def rule_options(validation)
      rule_option_keys(validation).map do |key|
        value = validation[:options][key]
        (value.is_a?(Numeric) || value.is_a?(Symbol)) ? "#{key} #{value}" : key.to_s
      end
    end

    def association_line(association)
      line = "#{association[:macro]} #{association[:name]}"
      line += " through #{association[:through]}" if association[:through]
      line += " (polymorphic)" if association[:polymorphic]
      line
    end
  end
end
