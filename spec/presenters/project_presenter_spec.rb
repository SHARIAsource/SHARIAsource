require 'rails_helper'

RSpec.describe ProjectPresenter do
  describe '#dates' do
    # A project is dated by the day its record was made. The day is
    # mid-month, so the AH month and year hold even if the day the
    # conversion gives moves by one or two (see #162).
    it 'shows the AH and CE day, month and year the project was made' do
      presenter = ProjectPresenter.new(build(:project, created_at: Time.utc(2019, 3, 20, 12)))
      day = presenter.lunar_hijri_day
      expect(presenter.dates).to eq "#{day} Rajab 1440 / 20 March 2019"
    end
  end
end
