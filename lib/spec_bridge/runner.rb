# frozen_string_literal: true

module SpecBridge
  # Wires the whole pipeline together: parse spec.md -> analyze the models ->
  # match requirements against code + tests -> render the report. This is
  # what the `spec_bridge` executable and the `spec_bridge:verify` rake task
  # call.
  class Runner
    # report:   the rendered text
    # results:  one MatchResult per requirement
    # warnings: non-fatal problems (duplicate ids, no test files, LLM errors)
    Result = Struct.new(:report, :results, :warnings)

    class Result
      def gaps
        results.reject(&:covered?)
      end

      # True only when there was something to verify and all of it is covered.
      def success?
        results.any? && gaps.empty?
      end
    end

    TYPES = {"FR" => :functional, "SC" => :success_criterion}.freeze

    # model_class: an ActiveRecord model, or an Array of them
    # spec_glob:   a glob (or Array of globs) of test files to search
    # only:        "FR" or "SC" to verify just one kind of requirement
    def initialize(spec_md_path:, model_class:, spec_glob: nil, llm_client: nil, only: nil)
      @spec_md_path = spec_md_path.to_s
      @model_classes = Array(model_class)
      @spec_globs = Array(spec_glob).map(&:to_s)
      @llm_client = llm_client
      @only = only && TYPES.fetch(only.to_s.upcase) { raise Error, "only: must be FR or SC, got #{only.inspect}" }
    end

    # Kept for callers that only want the text.
    def call
      run.report
    end

    def run
      parser = SpecMdParser.new(SpecMdParser.read(@spec_md_path))
      requirements = parser.parse
      requirements = requirements.select { |requirement| requirement.type == @only } if @only
      spec_files = spec_file_contents
      matcher = RequirementMatcher.new(
        analysis: @model_classes.map { |model_class| CodebaseAnalyzer.analyze(model_class) },
        spec_files: spec_files,
        llm_client: @llm_client
      )
      results = matcher.match(requirements)

      Result.new(
        report: ReportGenerator.new(results).render,
        results: results,
        warnings: warnings_for(parser, spec_files) + matcher.warnings
      )
    end

    private

    def warnings_for(parser, spec_files)
      warnings = []
      duplicates = parser.duplicate_ids
      warnings << "Duplicate requirement ids in #{@spec_md_path}: #{duplicates.join(", ")}" if duplicates.any?
      if @spec_globs.any? && spec_files.empty?
        warnings << "No test files matched #{@spec_globs.join(", ")}; nothing can be reported as covered."
      end
      warnings
    end

    def spec_file_contents
      paths = @spec_globs.flat_map { |glob| Dir.glob(glob) }.uniq.sort.select { |path| File.file?(path) }
      paths.to_h { |path| [display_path(path), File.read(path, encoding: "bom|utf-8").scrub] }
    end

    def display_path(path)
      absolute = File.expand_path(path)
      prefix = File.join(Dir.pwd, "")
      absolute.start_with?(prefix) ? absolute.delete_prefix(prefix) : path
    end
  end
end
