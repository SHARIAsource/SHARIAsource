class SearchFilters
  include ActiveAttr::Model

  attribute :q
  attribute :date_from
  attribute :date_to
  attribute :date_format, default: 'ce'
  attribute :language
  attribute :contributor
  attribute :topic
  attribute :theme
  attribute :region
  attribute :era
  attribute :document_type
  attribute :sort
  attribute :page, default: 1

  # The page of results to show. A page that is missing, below 1 or not a
  # number is the first. Solr refuses a negative start, and one too large
  # for 32 bits, so no page is above a million, far past any last page.
  # to_s comes first because page[]=2 sends a list, which has no to_i.
  def page
    super.to_s.to_i.clamp(1, 1_000_000)
  end

  # Reads a From or To date as the search form sends it: mm/dd/yyyy for CE
  # and yyyy/mm/dd for AH. Returns nil when the date is empty or is not a
  # date. The search page and the admin's quick create both use it.
  def parse_date(date, to:)
    # -1 keeps an empty part after a last slash, so 01/01/1950/ is not a date.
    parts = date.to_s.split('/', -1)
    return unless parts.length == 3 && parts.all? { |part| part.match?(/\A\d{1,4}\z/) }

    case date_format
    when 'ce' # mm/dd/yyyy
      # A document's date is a Date, which keeps the Julian calendar before
      # 1582 and so has a 29 February 1500. The index holds the date as a
      # time made of its numbers, where that day rolls into 1 March. The
      # check below is the Date's, and Time.utc rolls the same way, so a
      # bound lands where the index put the document.
      month, day, year = parts.map(&:to_i)
      Time.utc(year, month, day) if year > 0 && Date.valid_date?(year, month, day)
    when 'ah' # yyyy/mm/dd
      year, month, day = parts.map(&:to_i)
      return unless year > 0 && month.between?(1, 12) && day.between?(1, 30)

      # The index holds an AH date as a time made of its Hijri numbers, so a
      # day past the end of February rolls into March, as Time.utc rolls it
      # here. No document is dated the 30th of the second month: as a From
      # date it starts the third month, and as a To date it ends the second.
      month, day = to ? [2, 29] : [3, 1] if month == 2 && day == 30
      Time.utc(year, month, day)
    end
  end
end
