# frozen_string_literal: true

require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false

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

  create_table :accounts do |t|
    t.string :name
    t.string :type
    t.integer :plan, default: 0
    t.references :owner, polymorphic: true
    t.timestamps
  end

  create_table :memberships do |t|
    t.integer :user_id
    t.integer :account_id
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

# The models below exist to exercise the less common corners of
# ActiveRecord reflection: validates_with, callback objects, conditional
# validations, polymorphic and through associations, enums, STI, abstract
# classes and a model whose table does not exist.

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

class ReservedNameValidator < ActiveModel::Validator
  def validate(record)
    record.errors.add(:name, "is reserved") if record.name == "admin"
  end
end

class AuditLogger
  def before_destroy(_record)
    true
  end
end

class Account < ApplicationRecord
  belongs_to :owner, polymorphic: true, optional: true
  has_many :memberships
  has_many :users, through: :memberships

  enum :plan, {free: 0, pro: 1}

  validates :name, presence: true, if: :persisted?
  validates_with ReservedNameValidator
  validate :name_has_no_spaces

  before_validation :strip_name
  after_commit :notify_owner
  before_destroy AuditLogger.new
  before_save { self.name = name.to_s }

  private

  def name_has_no_spaces
    errors.add(:name, "has spaces") if name.to_s.include?(" ")
  end

  def strip_name
    self.name = name.to_s.strip
  end

  def notify_owner
  end
end

class TeamAccount < Account
  validates :name, length: {maximum: 40}
end

class Membership < ApplicationRecord
  belongs_to :user
  belongs_to :account
end

class Ghost < ApplicationRecord
end
