require 'rails_helper'

RSpec.describe NamedFilter, type: :model do
  # The admin form offers a blank parent, but `belongs_to :parent` is
  # required under config.load_defaults 5.0. No issue filed yet.
  it 'saves a filter without a parent' do
    pending('fails on main: a filter without a parent fails "Parent must exist"')
    expect(NamedFilter.new(name: 'Top level')).to be_valid
  end
end
