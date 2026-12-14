# frozen_string_literal: true

# A two-model "application" small enough to read in one go. It keeps its
# database in memory, so loading this file is all the setup the example needs.

require "active_record"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false

ActiveRecord::Schema.define do
  create_table :accounts do |t|
    t.string :email, null: false
    t.string :password
    t.integer :role, default: 0, null: false
    t.timestamps
  end

  create_table :sessions do |t|
    t.references :account, null: false
    t.string :token, null: false
    t.timestamps
  end
end

class Account < ActiveRecord::Base
  has_many :sessions, dependent: :destroy

  enum :role, {member: 0, admin: 1}

  validates :email, presence: true, uniqueness: true
  validates :password, length: {minimum: 12}

  before_validation :normalize_email

  private

  def normalize_email
    self.email = email.to_s.strip.downcase
  end
end

class Session < ActiveRecord::Base
  belongs_to :account

  validates :token, presence: true, uniqueness: true
end
