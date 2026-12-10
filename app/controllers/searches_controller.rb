class SearchesController < ApplicationController
  def show
    @filters = SearchFilters.new permitted_params
    date_from, date_to = parse_dates
    @languages = Language.rank(:sort_order)
    @contributors = User.joins(:documents).distinct
    @topics = Topic.all
    @themes = Theme.all
    @regions = Region.hash_tree
    @eras = Era.hash_tree
    @document_types = DocumentType.hash_tree
    @authors = User.find(@filters.contributor).map(&:author).reject(&:nil?) if @filters.contributor
    if @authors.present?
      indirect = Document.joins(:authors).where(authors: { id: @authors.map(&:id)}).map(&:contributor_ids).flatten.uniq
      @filters.contributor = (@filters.contributor.map(&:to_i) + indirect).uniq
    end
    @search = Document.search do |query|
      query.fulltext @filters.q
      query.with(:published, true)
      query.with(:topic_ids, @filters.topic) if @filters.topic
      query.with(:theme_ids, @filters.theme) if @filters.theme
      query.with(:language_id, @filters.language) if @filters.language
      query.with(:contributor_ids, @filters.contributor) if @filters.contributor
      query.with(:region_ids, @filters.region) if @filters.region
      query.with(:era_ids, @filters.era) if @filters.era
      if @filters.document_type
        query.with(:document_type_id, @filters.document_type)
      end
      if @filters.sort.present?
        query.order_by(order_field(@filters.sort),
                       order_direction(@filters.sort))
      end
      # date_to is the day after the To date (see parse_dates), so less_than
      # keeps a document dated any time on the To date.
      if @filters.date_format == 'ce'
        query.with(:gregorian_date).greater_than_or_equal_to(date_from) if date_from
        query.with(:gregorian_date).less_than(date_to) if date_to
      elsif @filters.date_format == 'ah'
        query.with(:lunar_hijri_date).greater_than_or_equal_to(date_from) if date_from
        query.with(:lunar_hijri_date).less_than(date_to) if date_to
      end
      query.paginate page: @filters.page, per_page: 20
    end
  end

  private

  def permitted_params
    params.permit(:utf8, :q, :date_from, :date_to, :date_format, :sort, :page,
                  document_type: [], language: [], contributor: [], topic: [],
                  theme: [], region: [], era: [])
  end

  def order_field(order)
    case order
    when 'recent' then :gregorian_date
    when 'oldest' then :gregorian_date
    when 'author' then :sort_author
    end
  end

  def order_direction(order)
    order == 'recent' ? :desc : :asc
  end

  # The From and To bounds of the date filter. A bound is nil when its field
  # is empty or is not a date, and the search leaves it out (see #147).
  def parse_dates
    date_from = parse_date(@filters.date_from, to: false)
    date_to = parse_date(@filters.date_to, to: true)
    [date_from, date_to && date_to + 1.day]
  end

  def parse_date(date, to:)
    # -1 keeps an empty part after a last slash, so 01/01/1950/ is not a date.
    parts = date.to_s.split('/', -1)
    return unless parts.length == 3 && parts.all? { |part| part.match?(/\A\d{1,4}\z/) }

    case @filters.date_format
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

