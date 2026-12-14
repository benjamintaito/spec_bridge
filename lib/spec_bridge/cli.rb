# frozen_string_literal: true

require "optparse"

module SpecBridge
  # Command-line front end, used by `exe/spec_bridge` and by the
  # `spec_bridge:verify` rake task.
  #
  # Exit status: 0 when every requirement is covered, 1 when there are gaps
  # (or no requirements at all), 2 when the run could not be performed.
  class CLI
    EXIT_OK = 0
    EXIT_GAPS = 1
    EXIT_ERROR = 2
    DEFAULT_TEST_GLOBS = ["spec/models/**/*_spec.rb", "test/models/**/*_test.rb"].freeze

    def initialize(argv, out: $stdout, err: $stderr, root: Dir.pwd)
      @argv = argv.dup
      @out = out
      @err = err
      @root = root.to_s
      @options = {models: [], requires: [], tests: [], fail_on_gaps: true}
    end

    def run
      parser.parse!(@argv)
      return finish(parser.help, EXIT_OK) if @options[:help]
      return finish("spec_bridge #{VERSION}", EXIT_OK) if @options[:version]

      validate_options
      result = runner.run
      @out.puts "Analyzing #{@spec_label}...", "", result.report
      result.warnings.each { |warning| @err.puts "warning: #{warning}" }
      (result.success? || !@options[:fail_on_gaps]) ? EXIT_OK : EXIT_GAPS
    rescue OptionParser::ParseError, Error => e
      @err.puts "spec_bridge: #{e.message}", "Run `spec_bridge --help` for usage."
      EXIT_ERROR
    end

    private

    def finish(message, status)
      @out.puts message
      status
    end

    def parser
      @parser ||= OptionParser.new do |opts|
        opts.banner = "Usage: spec_bridge --spec PATH --model NAME[,NAME...] [options]"
        opts.separator ""
        opts.on("-s", "--spec PATH", "Spec Kit spec.md to verify") { |v| @options[:spec] = v }
        opts.on("-m", "--model NAMES", Array, "ActiveRecord model(s) implementing the feature") { |v| @options[:models].concat(v) }
        opts.on("-t", "--tests GLOB", "Test files to search; repeatable",
          "(default: #{DEFAULT_TEST_GLOBS.join(", ")})") { |v| @options[:tests] << v }
        opts.on("-r", "--require FILE", "Ruby file to load first, e.g. ./config/environment") { |v| @options[:requires] << v }
        opts.on("--only TYPE", %w[FR SC], "Verify only FR or only SC requirements") { |v| @options[:only] = v }
        opts.on("--llm", "Let an LLM arbitrate ambiguous requirements (needs ANTHROPIC_API_KEY)") { @options[:llm] = true }
        opts.on("--llm-model ID", "Model to use with --llm (default: #{LlmClient::DEFAULT_MODEL})") { |v| @options[:llm_model] = v }
        opts.on("--no-fail", "Exit 0 even when requirements are not covered") { @options[:fail_on_gaps] = false }
        opts.on("-v", "--version", "Print the version") { @options[:version] = true }
        opts.on("-h", "--help", "Print this help") { @options[:help] = true }
      end
    end

    def validate_options
      raise Error, "--spec is required" unless @options[:spec]
      raise Error, "--model is required" if @options[:models].empty?
      raise Error, "unexpected arguments: #{@argv.join(" ")}" if @argv.any?

      @spec_label = @options[:spec]
      @options[:spec] = File.expand_path(@options[:spec], @root)
      raise Error, "no spec.md found at #{@options[:spec]}" unless File.file?(@options[:spec])
    end

    def runner
      @options[:requires].each { |file| load_file(file) }
      Runner.new(
        spec_md_path: @options[:spec],
        model_class: @options[:models].map { |name| constantize(name) },
        spec_glob: test_globs.map { |glob| File.expand_path(glob, @root) },
        llm_client: llm_client,
        only: @options[:only]
      )
    end

    def test_globs
      @options[:tests].empty? ? DEFAULT_TEST_GLOBS : @options[:tests]
    end

    def load_file(file)
      require(file.start_with?(".") ? File.expand_path(file, @root) : file)
    rescue LoadError => e
      raise Error, "cannot load #{file}: #{e.message}"
    end

    def constantize(name)
      Object.const_get(name.strip)
    rescue NameError
      raise Error, "model #{name.strip} is not defined (is the application loaded? see --require)"
    end

    def llm_client
      return unless @options[:llm]

      client = @options[:llm_model] ? LlmClient.new(model: @options[:llm_model]) : LlmClient.new
      raise Error, "--llm needs the ANTHROPIC_API_KEY environment variable" unless client.configured?

      client
    end
  end
end
