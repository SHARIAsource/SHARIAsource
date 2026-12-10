class AttachedFile < ActiveRecord::Base
  belongs_to :user
  # A file uploaded on the form of a record not yet saved has only a
  # token; token_or_attachable states the rule.
  belongs_to :attachable, polymorphic: true, autosave: true, optional: true

  validates :user, presence: true
  # A file the uploader refuses has its own error, which gives the reason.
  validates :file, presence: true, unless: :file_integrity_error
  validate :token_or_attachable
  before_save :clear_token, :if => :attachable

  mount_uploader :file, AttachedFileUploader

  # The shape of the tokens the admin forms make with
  # SecureRandom.urlsafe_base64.
  TOKEN_FORMAT = /\A[A-Za-z0-9_-]{1,64}\z/

  # A token sent in a request, or nil unless it is a string of that shape.
  # A list would match several tokens, and a hash cannot be cast.
  def self.token_from(value)
    value if value.is_a?(String) && TOKEN_FORMAT.match?(value)
  end

  def self.registered_attachable?(class_name)
    HasManyAttachedFiles.registered_attachable?(class_name)
  end

  def self.find_attachable(options)
    type = options[:type]
    id = options[:id].to_i

    raise "Unregistered type: '#{type}'" unless registered_attachable?(type)

    type.constantize.find(id)
  end

  private

  def token_or_attachable
    if !(token || attachable)
      self.errors[:base] << "Token OR Attachable required"
    end
  end

  def clear_token
    # Clear token is file has been attached to a persisted model
    self.token = nil
  end
end
