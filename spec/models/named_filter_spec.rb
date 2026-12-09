require 'rails_helper'

RSpec.describe NamedFilter, type: :model do
  # The admin form offers a blank parent for a top-level filter.
  it 'saves a filter without a parent' do
    expect(NamedFilter.create(name: 'Top level')).to be_persisted
  end
end
