# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"

# Boots a minimal Rails application in a separate process, so the Railtie is
# loaded the way Bundler.require would load it and the rake task runs for real.
RSpec.describe "Rails integration" do
  let(:app_script) do
    <<~RUBY
      require "rails"
      require "active_record/railtie"
      require "spec_bridge"

      class DummyApp < Rails::Application
        config.root = ENV.fetch("APP_ROOT")
        config.eager_load = false
        config.logger = Logger.new(IO::NULL)
        config.secret_key_base = "test"
        config.load_defaults Rails::VERSION::STRING.to_f
      end

      class Customer < ActiveRecord::Base
        validates :email, presence: true, uniqueness: true
      end

      DummyApp.load_tasks
      Rake::Task[:environment].enhance do
        ActiveRecord::Schema.verbose = false
        ActiveRecord::Schema.define { create_table(:customers) { |t| t.string :email } }
      end
      Rake::Task["spec_bridge:verify"].invoke
    RUBY
  end

  def rake_verify(env)
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "specs", "001-customers"))
      FileUtils.mkdir_p(File.join(root, "spec", "models"))
      File.write(File.join(root, "specs", "001-customers", "spec.md"), <<~MD)
        - **FR-001**: System MUST validate that email is unique
        - **FR-002**: System MUST support two factor authentication
      MD
      File.write(File.join(root, "spec", "models", "customer_spec.rb"), "it 'requires a unique email' do end\n")
      File.write(File.join(root, "app.rb"), app_script)
      FileUtils.mkdir_p(File.join(root, "config"))
      File.write(File.join(root, "config", "environment.rb"), "Rails.application.initialize!\n")

      lib = File.expand_path("../../lib", __dir__)
      env = {"APP_ROOT" => root, "DATABASE_URL" => "sqlite3::memory:", "RAILS_ENV" => "test"}.merge(env)
      Open3.capture3(env, RbConfig.ruby, "-I", lib, File.join(root, "app.rb"), chdir: root)
    end
  end

  it "registers spec_bridge:verify, which reports gaps and exits 1" do
    stdout, stderr, status = rake_verify("FEATURE" => "001-customers", "MODEL" => "Customer")

    expect(stderr).to eq("")
    expect(stdout).to include("✓ FR-001", "spec: spec/models/customer_spec.rb (email, unique)", "✗ FR-002")
    expect(status.exitstatus).to eq(1)
  end

  it "exits 0 when the only requirement checked is covered" do
    Dir.mktmpdir do |dir|
      spec = File.join(dir, "spec.md")
      File.write(spec, "- **FR-001**: System MUST validate that email is unique\n")
      stdout, _, status = rake_verify("SPEC" => spec, "MODEL" => "Customer")

      expect(stdout).to include("Summary: 1/1 requirements fully covered.")
      expect(status.exitstatus).to eq(0)
    end
  end

  it "exits 0 with FAIL_ON_GAPS=0" do
    _, _, status = rake_verify("FEATURE" => "001-customers", "MODEL" => "Customer", "FAIL_ON_GAPS" => "0")
    expect(status.exitstatus).to eq(0)
  end

  it "exits 2 with a usage line when FEATURE and MODEL are missing" do
    _, stderr, status = rake_verify({})

    expect(stderr).to include("--spec is required", "Usage: rails spec_bridge:verify")
    expect(status.exitstatus).to eq(2)
  end
end
