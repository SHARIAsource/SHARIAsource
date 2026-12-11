require 'rails_helper'

RSpec.describe AttachedFile do
  # A file belongs to a saved record or, until its record is saved, to
  # the token of the form it was uploaded on.
  it 'refuses a file that has neither a token nor a record' do
    attached = AttachedFile.new

    expect(attached).not_to be_valid
    expect(attached.errors[:base]).to eq ['Token OR Attachable required']
    expect(attached.errors.full_messages).to include 'Token OR Attachable required'
  end

  it 'has no such error when the file has a token' do
    attached = AttachedFile.new(token: 'example-token')
    attached.valid?

    expect(attached.errors[:base]).to be_empty
  end
end
