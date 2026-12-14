# frozen_string_literal: true

# Not a real spec — a text fixture read by RequirementMatcher's keyword search.
# Renamed away from *_spec.rb on purpose so RSpec doesn't try to execute it.

RSpec.describe User do
  it "requires a unique email" do
    expect(User.new(email: "user@example.com")).to respond_to(:email)
  end
end
