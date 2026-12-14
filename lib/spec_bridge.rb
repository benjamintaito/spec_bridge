# frozen_string_literal: true

require_relative "spec_bridge/version"

module SpecBridge
  class Error < StandardError; end
end

require_relative "spec_bridge/requirement"
require_relative "spec_bridge/spec_md_parser"
require_relative "spec_bridge/keywords"
require_relative "spec_bridge/model_analysis"
require_relative "spec_bridge/codebase_analyzer"
require_relative "spec_bridge/llm_client"
require_relative "spec_bridge/match_result"
require_relative "spec_bridge/requirement_matcher"
require_relative "spec_bridge/report_generator"
require_relative "spec_bridge/runner"
require_relative "spec_bridge/cli"
require_relative "spec_bridge/railtie" if defined?(Rails::Railtie)
