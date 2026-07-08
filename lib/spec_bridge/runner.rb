# frozen_string_literal: true

module SpecBridge
  # Wires the whole pipeline together: parse spec.md -> analyze the model ->
  # match requirements against code + specs -> render the report. This is
  # what the `spec_bridge:verify` rake task calls inside a host Rails app.
  class Runner
    def initialize(spec_md_path:, model_class:, spec_glob: nil, llm_client: nil)
      @spec_md_path = spec_md_path
      @model_class = model_class
      @spec_glob = spec_glob
      @llm_client = llm_client
    end

    def call
      requirements = SpecMdParser.parse(@spec_md_path)
      analysis = CodebaseAnalyzer.analyze(@model_class)
      matcher = RequirementMatcher.new(
        analysis: analysis,
        spec_files: spec_file_contents,
        llm_client: @llm_client
      )
      ReportGenerator.new(matcher.match(requirements)).render
    end

    private

    def spec_file_contents
      return [] unless @spec_glob

      Dir.glob(@spec_glob).map { |path| File.read(path) }
    end
  end
end
