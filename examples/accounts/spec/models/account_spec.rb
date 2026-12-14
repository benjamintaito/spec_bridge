# frozen_string_literal: true

require_relative "../../models"

RSpec.describe Account do
  def build(**attributes)
    Account.new(email: "ada@example.com", password: "correct horse battery", **attributes)
  end

  it "requires a unique email" do
    build.save!

    expect(build).not_to be_valid
  end

  it "normalizes the email to lowercase" do
    account = build(email: "  Grace@Example.COM ")
    account.valid?

    expect(account.email).to eq("grace@example.com")
  end

  it "has a member role by default and an admin role" do
    expect(build).to be_member
    expect(build(role: :admin)).to be_admin
  end
end
