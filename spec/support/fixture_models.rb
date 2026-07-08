# frozen_string_literal: true

require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")

ActiveRecord::Schema.define do
  create_table :users do |t|
    t.string :email
    t.string :password_digest
    t.boolean :active, default: true
  end

  create_table :sessions do |t|
    t.integer :user_id
    t.string :ip_address
  end
end

class User < ActiveRecord::Base
  has_many :sessions

  validates :email, presence: true, uniqueness: true
  validates :password_digest, length: {minimum: 8}

  before_save :normalize_email
  scope :active, -> { where(active: true) }

  private

  def normalize_email
    self.email = email&.downcase
  end
end

class Session < ActiveRecord::Base
  belongs_to :user
end
