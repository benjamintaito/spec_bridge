# frozen_string_literal: true

namespace :spec_bridge do
  desc "Verify a feature implementation against its Spec Kit specs/<feature>/spec.md"
  task verify: :environment do
    usage = "Usage: rails spec_bridge:verify FEATURE=001-user-authentication MODEL=User [SPEC_GLOB=spec/**/*_spec.rb]"
    feature = ENV["FEATURE"] || abort(usage)
    model_name = ENV["MODEL"] || abort(usage)

    spec_md_path = Rails.root.join("specs", feature, "spec.md")
    abort("No spec.md found at #{spec_md_path}") unless File.exist?(spec_md_path)

    runner = SpecBridge::Runner.new(
      spec_md_path: spec_md_path,
      model_class: model_name.constantize,
      spec_glob: ENV["SPEC_GLOB"] || Rails.root.join("spec", "models", "*_spec.rb").to_s
    )

    puts "Analyzing #{spec_md_path}...\n\n"
    puts runner.call
  end
end
