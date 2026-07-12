# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

module SpecBridge
  # Optional LLM backend for RequirementMatcher. Only consulted for
  # requirements where deterministic keyword matching found no evidence
  # either way — the LLM breaks ties on ambiguous phrasing, it doesn't
  # decide coverage on its own.
  class LlmClient
    class ConfigurationError < Error; end
    class RequestError < Error; end

    VERDICTS = %w[COVERED PARTIAL MISSING].freeze
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30

    def initialize(api_key: ENV["ANTHROPIC_API_KEY"], model: "claude-sonnet-5")
      @api_key = api_key
      @model = model
    end

    def classify(requirement, context: [])
      raise ConfigurationError, "ANTHROPIC_API_KEY not set" unless @api_key

      parse_verdict(request(prompt_for(requirement, context)))
    end

    private

    def prompt_for(requirement, context)
      <<~PROMPT
        You are auditing whether a Rails codebase satisfies a specification requirement.

        Requirement: #{requirement.text}

        Relevant code found by static analysis:
        #{context.empty? ? "(nothing matched)" : context.join("\n")}

        Reply with exactly one word: COVERED, PARTIAL, or MISSING.
      PROMPT
    end

    def request(prompt)
      uri = URI("https://api.anthropic.com/v1/messages")
      req = Net::HTTP::Post.new(uri)
      req["x-api-key"] = @api_key
      req["anthropic-version"] = "2023-06-01"
      req["content-type"] = "application/json"
      req.body = JSON.dump(
        model: @model,
        max_tokens: 10,
        messages: [{role: "user", content: prompt}]
      )

      Net::HTTP.start(
        uri.hostname, uri.port,
        use_ssl: true, open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT
      ) { |http| http.request(req) }
    end

    def parse_verdict(response)
      unless response.is_a?(Net::HTTPSuccess)
        raise RequestError, "Anthropic API returned #{response.code}: #{response.body}"
      end

      body = JSON.parse(response.body)
      text = body.dig("content", 0, "text").to_s.upcase
      VERDICTS.find { |verdict| text.include?(verdict) } || "MISSING"
    end
  end
end
