# frozen_string_literal: true

RSpec.describe SpecBridge::LlmClient do
  let(:requirement) do
    SpecBridge::Requirement.new(id: "FR-007", type: :functional, text: "System MUST lock accounts after five failures")
  end

  def classify(body:, context: ["User: validates email: uniqueness"], status: 200, delay: 0, **client_options)
    with_fake_api(body: body, status: status, delay: delay) do |base_url, requests|
      client = described_class.new(api_key: "test-key", base_url: base_url, **client_options)
      verdict = client.classify(requirement, context: context)
      [verdict, requests.pop]
    end
  end

  describe "configuration" do
    around do |example|
      saved = ENV.to_h.slice("ANTHROPIC_API_KEY", "SPEC_BRIDGE_LLM_MODEL")
      example.run
    ensure
      %w[ANTHROPIC_API_KEY SPEC_BRIDGE_LLM_MODEL].each { |key| ENV[key] = saved[key] }
    end

    it "defaults to a small current model" do
      ENV.delete("SPEC_BRIDGE_LLM_MODEL")
      expect(described_class.new(api_key: "k").model).to eq("claude-haiku-5-5")
    end

    it "takes the model from SPEC_BRIDGE_LLM_MODEL, and an explicit argument wins" do
      ENV["SPEC_BRIDGE_LLM_MODEL"] = "claude-sonnet-5-5"
      expect(described_class.new(api_key: "k").model).to eq("claude-sonnet-5-5")
      expect(described_class.new(api_key: "k", model: "claude-opus-5-5").model).to eq("claude-opus-5-5")
    end

    it "treats a missing, empty or blank API key as not configured" do
      ENV.delete("ANTHROPIC_API_KEY")
      [described_class.new, described_class.new(api_key: ""), described_class.new(api_key: "  ")].each do |client|
        expect(client).not_to be_configured
        expect { client.classify(requirement) }
          .to raise_error(SpecBridge::LlmClient::ConfigurationError, /ANTHROPIC_API_KEY/)
      end
    end
  end

  describe "the request" do
    it "sends the key, the model and only the requirement and the given context" do
      _, request = classify(body: api_message(text_block("MISSING")), model: "claude-haiku-5-5")
      payload = JSON.parse(request[:body])

      expect(request[:headers]).to match(/^x-api-key: test-key\r$/i).and match(/^anthropic-version: 2023-06-01\r$/i)
      expect(request[:headers]).to start_with("POST /v1/messages ")
      expect(payload.keys).to contain_exactly("model", "max_tokens", "system", "messages")
      expect(payload["model"]).to eq("claude-haiku-5-5")
      expect(payload["messages"].size).to eq(1)
      expect(payload["messages"][0]["content"]).to include(
        "Requirement FR-007: System MUST lock accounts after five failures",
        "User: validates email: uniqueness"
      )
    end

    it "caps the amount of context it sends" do
      context = Array.new(500) { |i| "line #{i} #{"x" * 500}" }
      _, request = classify(body: api_message(text_block("MISSING")), context: context)
      content = JSON.parse(request[:body])["messages"][0]["content"]

      expect(content).to include("line 79 ").and exclude("line 80 ")
      expect(content).to include("(420 more lines omitted)")
      expect(content.bytesize).to be < 20_000
    end

    it "says so when there is no context" do
      _, request = classify(body: api_message(text_block("MISSING")), context: [])
      expect(JSON.parse(request[:body])["messages"][0]["content"]).to include("(nothing)")
    end
  end

  describe "reading the answer" do
    it "returns the verdict" do
      %w[COVERED PARTIAL MISSING].each do |verdict|
        expect(classify(body: api_message(text_block(verdict))).first).to eq(verdict)
      end
    end

    it "tolerates case, whitespace and punctuation around the word" do
      expect(classify(body: api_message(text_block(" **Partial.**\n"))).first).to eq("PARTIAL")
    end

    it "reads the text block even when a thinking block comes first" do
      body = api_message({type: "thinking", thinking: "", signature: "sig"}, text_block("COVERED"))
      expect(classify(body: body).first).to eq("COVERED")
    end

    it "does not read 'NOT COVERED' as COVERED" do
      expect { classify(body: api_message(text_block("Not covered"))) }
        .to raise_error(SpecBridge::LlmClient::RequestError, /unexpected answer/)
    end

    it "raises instead of guessing when the answer is not one of the verdicts" do
      expect { classify(body: api_message(text_block("I cannot tell."))) }
        .to raise_error(SpecBridge::LlmClient::RequestError, /unexpected answer/)
    end

    it "raises when the response has no text block" do
      expect { classify(body: api_message(stop_reason: "max_tokens")) }
        .to raise_error(SpecBridge::LlmClient::RequestError, /unexpected answer/)
    end

    it "raises when the model refuses" do
      expect { classify(body: api_message(stop_reason: "refusal")) }
        .to raise_error(SpecBridge::LlmClient::RequestError, /declined/)
    end
  end

  describe "failures" do
    it "reports the API error message without echoing the whole body" do
      body = JSON.generate(type: "error", error: {type: "authentication_error", message: "invalid x-api-key"})
      expect { classify(body: body, status: 401) }
        .to raise_error(SpecBridge::LlmClient::RequestError, "API returned HTTP 401: invalid x-api-key")
    end

    it "handles an error response that is not JSON" do
      expect { classify(body: "<html>Bad Gateway</html>", status: 502) }
        .to raise_error(SpecBridge::LlmClient::RequestError, /HTTP 502: <html>Bad Gateway/)
    end

    it "handles a successful response that is not JSON" do
      expect { classify(body: "not json") }
        .to raise_error(SpecBridge::LlmClient::RequestError, /not valid JSON/)
    end

    it "handles a JSON body of the wrong shape" do
      expect { classify(body: "[1, 2]") }.to raise_error(SpecBridge::LlmClient::RequestError)
    end

    it "times out instead of hanging" do
      expect { classify(body: api_message(text_block("COVERED")), delay: 2, read_timeout: 0.2) }
        .to raise_error(SpecBridge::LlmClient::RequestError, /request to 127.0.0.1 failed.*Timeout/)
    end

    it "wraps connection errors" do
      server = TCPServer.new("127.0.0.1", 0)
      port = server.addr[1]
      server.close
      client = described_class.new(api_key: "test-key", base_url: "http://127.0.0.1:#{port}")

      expect { client.classify(requirement) }
        .to raise_error(SpecBridge::LlmClient::RequestError, /request to 127.0.0.1 failed/)
    end

    it "never includes the API key in an error message" do
      expect { classify(body: "{}", status: 500) }.to raise_error do |error|
        expect(error.message).not_to include("test-key")
      end
    end
  end
end
