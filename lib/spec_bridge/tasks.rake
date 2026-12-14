# frozen_string_literal: true

namespace :spec_bridge do
  desc "Verify models against a Spec Kit spec.md: FEATURE=001-user-auth MODEL=User[,Session] " \
       "[SPEC=path] [SPEC_GLOB=glob] [ONLY=FR|SC] [LLM=1] [FAIL_ON_GAPS=0]"
  task verify: :environment do
    feature = ENV["FEATURE"].to_s
    spec = ENV["SPEC"].to_s
    spec = File.join("specs", feature, "spec.md") if spec.empty? && !feature.empty?

    argv = []
    argv.push("--spec", spec) unless spec.empty?
    argv.push("--model", ENV["MODEL"]) unless ENV["MODEL"].to_s.empty?
    argv.push("--tests", ENV["SPEC_GLOB"]) unless ENV["SPEC_GLOB"].to_s.empty?
    argv.push("--only", ENV["ONLY"]) unless ENV["ONLY"].to_s.empty?
    argv.push("--llm") if %w[1 true yes].include?(ENV["LLM"].to_s.downcase)
    argv.push("--no-fail") if %w[0 false no].include?(ENV["FAIL_ON_GAPS"].to_s.downcase)

    status = SpecBridge::CLI.new(argv, root: Rails.root).run
    if status == SpecBridge::CLI::EXIT_ERROR
      warn "Usage: rails spec_bridge:verify FEATURE=001-user-authentication MODEL=User"
    end
    exit status unless status.zero?
  end
end
