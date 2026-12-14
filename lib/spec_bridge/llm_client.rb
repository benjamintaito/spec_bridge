# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

module SpecBridge
  # Optional LLM backend for RequirementMatcher, talking to the Anthropic
  # Messages API over plain Net::HTTP (no extra dependency). It is only
  # consulted for requirements the keyword pass could not settle, and its
  # answer never produces a :covered verdict.
  #
  # Anything other than a clean one-word answer raises RequestError; the
  # matcher then keeps its deterministic verdict.
  class LlmClient
    class ConfigurationError < Error; end

    class RequestError < Error; end

    VERDICTS = %w[COVERED PARTIAL MISSING].freeze
    DEFAULT_MODEL = "claude-haiku-5-5"
    DEFAULT_BASE_URL = "https://api.anthropic.com"
    API_VERSION = "2023-06-01"
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30
    # Room for a model that thinks before answering; the answer is one word.
    MAX_TOKENS = 1024
    MAX_CONTEXT_LINES = 80
    MAX_LINE_LENGTH = 200

    SYSTEM_PROMPT = <<~PROMPT
      You audit whether a Rails codebase satisfies one requirement from a specification.
      You are shown the requirement and what static analysis found: the declarations of
      the relevant models and the descriptions of existing tests. You are not shown source code.
      Answer with exactly one word:
      COVERED - the declarations implement the requirement and a test description exercises it.
      PARTIAL - there is some evidence, but not enough to be sure.
      MISSING - nothing shown relates to the requirement.
    PROMPT

    attr_reader :model

    def initialize(
      api_key: ENV["ANTHROPIC_API_KEY"],
      model: ENV["SPEC_BRIDGE_LLM_MODEL"],
      base_url: ENV["ANTHROPIC_BASE_URL"],
      open_timeout: OPEN_TIMEOUT,
      read_timeout: READ_TIMEOUT
    )
      @api_key = api_key.to_s.strip
      @model = presence(model) || DEFAULT_MODEL
      @base_url = presence(base_url) || DEFAULT_BASE_URL
      @open_timeout = open_timeout
      @read_timeout = read_timeout
    end

    def configured?
      !@api_key.empty?
    end

    # Returns "COVERED", "PARTIAL" or "MISSING".
    def classify(requirement, context: [])
      raise ConfigurationError, "ANTHROPIC_API_KEY is not set" unless configured?

      parse_verdict(post(payload(requirement, context)))
    end

    private

    def presence(value)
      value = value.to_s.strip
      value.empty? ? nil : value
    end

    def payload(requirement, context)
      {
        model: @model,
        max_tokens: MAX_TOKENS,
        system: SYSTEM_PROMPT,
        messages: [{role: "user", content: prompt_for(requirement, context)}]
      }
    end

    def prompt_for(requirement, context)
      lines = context.first(MAX_CONTEXT_LINES).map { |line| line.to_s[0, MAX_LINE_LENGTH] }
      lines << "(#{context.size - MAX_CONTEXT_LINES} more lines omitted)" if context.size > MAX_CONTEXT_LINES

      <<~PROMPT
        Requirement #{requirement.id}: #{requirement.text}

        Found by static analysis:
        #{lines.empty? ? "(nothing)" : lines.join("\n")}
      PROMPT
    end

    def post(payload)
      uri = URI.join(@base_url, "/v1/messages")
      request = Net::HTTP::Post.new(uri)
      request["x-api-key"] = @api_key
      request["anthropic-version"] = API_VERSION
      request["content-type"] = "application/json"
      request.body = JSON.generate(payload)

      Net::HTTP.start(
        uri.hostname, uri.port,
        use_ssl: uri.scheme == "https", open_timeout: @open_timeout, read_timeout: @read_timeout
      ) { |http| http.request(request) }
    rescue Timeout::Error, SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError, Net::ProtocolError => e
      raise RequestError, "request to #{uri.host} failed (#{e.class}: #{e.message})"
    end

    def parse_verdict(response)
      unless response.is_a?(Net::HTTPSuccess)
        raise RequestError, "API returned HTTP #{response.code}: #{error_message(response.body)}"
      end

      body = JSON.parse(response.body)
      raise RequestError, "the model declined to answer" if body["stop_reason"] == "refusal"

      # The first content block is not always text (a thinking block may precede it).
      text = Array(body["content"]).find { |block| block.is_a?(Hash) && block["type"] == "text" }&.fetch("text", nil)
      text.to_s.upcase[/\A[^A-Z]*(#{VERDICTS.join("|")})\b/o, 1] ||
        raise(RequestError, "unexpected answer from the model: #{text.to_s[0, 80].inspect}")
    rescue JSON::ParserError, TypeError
      raise RequestError, "API returned a body that is not valid JSON"
    end

    def error_message(body)
      parsed = JSON.parse(body.to_s)
      (parsed.is_a?(Hash) && parsed.dig("error", "message")) || body.to_s[0, 200]
    rescue JSON::ParserError, TypeError
      body.to_s[0, 200]
    end
  end
end
