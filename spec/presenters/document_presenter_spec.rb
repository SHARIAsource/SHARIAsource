require 'rails_helper'

RSpec.describe DocumentPresenter do
  describe '#dates' do
    # A document with no year is dated by the day its record was made. The
    # day is mid-month, so the AH month and year hold even if the day the
    # conversion gives moves by one or two (see #162).
    it 'shows the AH day, month and year of a document with no year' do
      document = build(:document, gregorian_year: nil, created_at: Time.utc(2019, 3, 20, 12))
      day = document.lunar_hijri_day
      expect(DocumentPresenter.new(document).dates).to eq "#{day} Rajab 1440 / 20 March 2019"
    end
  end
end
