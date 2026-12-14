# frozen_string_literal: true

require_relative "lib/spec_bridge/version"

Gem::Specification.new do |spec|
  spec.name = "spec_bridge"
  spec.version = SpecBridge::VERSION
  spec.authors = ["Benjamín Taito"]
  spec.email = ["benjamintaito@gmail.com"]

  spec.summary = "Verifies Rails models against GitHub Spec Kit spec.md requirements."
  spec.description = "SpecBridge parses the FR-xxx/SC-xxx requirements of a Spec Kit spec.md, " \
                     "compares them with what your ActiveRecord models declare and with your " \
                     "existing tests, and reports which requirements are implemented and tested, " \
                     "implemented but untested, or missing."
  spec.homepage = "https://github.com/benjamintaito/spec_bridge"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["rubygems_mfa_required"] = "true"

  # An explicit list, so the package does not depend on git being available
  # and never picks up tests, examples or tooling configuration.
  spec.files = Dir.glob("{lib,exe}/**/*", base: __dir__).select { |f| File.file?(File.join(__dir__, f)) } +
    %w[CHANGELOG.md LICENSE.txt README.md]
  spec.bindir = "exe"
  spec.executables = ["spec_bridge"]
  spec.require_paths = ["lib"]

  spec.add_dependency "activerecord", ">= 7.0", "< 9"
end
