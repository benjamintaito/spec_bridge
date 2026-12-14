# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in spec_bridge.gemspec
gemspec

# CI sets ACTIVERECORD_VERSION (e.g. "7.2") to test against one Rails series.
rails_version = ENV["ACTIVERECORD_VERSION"].to_s
rails_constraint = rails_version.empty? ? [] : ["~> #{rails_version}.0"]

gem "activerecord", *rails_constraint
gem "railties", *rails_constraint # only to test the Railtie and the rake task

gem "irb"
gem "rake", "~> 13.0"
gem "rspec", "~> 3.0"
gem "sqlite3", (rails_version.start_with?("7.0", "7.1") ? "~> 1.4" : "~> 2.1")
gem "standard", "~> 1.40"
