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
    date_from = @filters.parse_date(@filters.date_from, to: false)
    date_to = @filters.parse_date(@filters.date_to, to: true)
    [date_from, date_to && date_to + 1.day]
  end
end

