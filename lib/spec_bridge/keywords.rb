# frozen_string_literal: true

module SpecBridge
  # Turns requirement prose, model declarations and test files into
  # comparable terms. Words are lowercased, split on anything that is not a
  # letter or a digit (so `password_digest` and `TwoFactor` become two terms
  # each) and reduced to a crude stem, so "accounts" matches "account" and
  # "uniqueness" matches "unique".
  #
  # The stemmer is deliberately small. It is applied to both sides of every
  # comparison, so it only has to be consistent, not linguistically correct.
  module Keywords
    # Words that say nothing about which requirement is being discussed:
    # articles, modals, and the verbs every requirement starts with.
    STOPWORDS = %w[
      a able about after all also an and any are as at be been before being
      between both but by can could do does each either enforce ensure every
      for from had handle has have if in into is it its may might must no not
      of on only or other our per provide shall should so such support system
      than that the their them then there these they this those to under up
      use user using validate via was were when where which while who will
      with within without would
    ].freeze

    MIN_LENGTH = 3
    CLARIFICATION_MARKER = /\[NEEDS CLARIFICATION.*?\]/im

    module_function

    # Distinct, meaningful terms of a requirement, as a Hash of
    # stem => the word as written, in order of appearance.
    def extract(text, ignore: [])
      ignored = ignore.to_set { |word| stem(word.to_s.downcase) }
      words(text.to_s.gsub(CLARIFICATION_MARKER, " ")).each_with_object({}) do |word, found|
        next if word.length < MIN_LENGTH || word.match?(/\A\d+\z/)

        stemmed = stem(word)
        next if STOPWORD_STEMS.include?(stemmed) || ignored.include?(stemmed)

        found[stemmed] ||= word
      end
    end

    # Every stem present in a piece of code or prose.
    def stems(text)
      words(text).to_set { |word| stem(word) }
    end

    def words(text)
      text.to_s.scrub
        .gsub(/([a-z])([A-Z])/, '\1 \2')
        .downcase
        .scan(/[a-z0-9]+/)
    end

    def stem(word)
      stemmed = word
      stemmed = stemmed.sub(/ies\z/, "y") if stemmed.length > 4
      stemmed = stemmed.chop if stemmed.length > 3 && stemmed.end_with?("s") && !stemmed.end_with?("ss", "us", "is")
      stemmed = strip_suffix(stemmed)
      stemmed = stemmed.chop if stemmed.length > 4 && stemmed.end_with?("e")
      stemmed
    end

    def strip_suffix(word)
      case word
      when /\A(.{3,})ness\z/ then $1
      when /\A(.{3,}t)ion\z/ then $1
      when /\A(.{4,})(?:ing|ed)\z/ then undouble($1)
      else word
      end
    end

    # "shipp" (from "shipping") -> "ship"; "bill" (from "billing") stays.
    def undouble(word)
      word.match?(/([^aeiouls])\1\z/) ? word.chop : word
    end

    STOPWORD_STEMS = STOPWORDS.to_set { |word| stem(word) }.freeze
  end
end
