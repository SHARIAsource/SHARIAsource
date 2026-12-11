require 'will_paginate/array'

class ProjectsController < ApplicationController
  before_action :fetch_data, :fetch_filters

  def show
    if !allowed_to_view
      redirect_to root_path

      return
    end
  end

  private
  def fetch_filters
    filter_ids = params[:named_filter_id]
    # clicking a filter updates the URL, see if anything has been selected
    if filter_ids.present?
      # Usually a list, but ?named_filter_id=5 gives one id.
      @filters = NamedFilter.find(Array(filter_ids))
      @check_filters = true
    else
      @filters = @project.named_filters.to_ary
      @check_filters = false
    end
    if @filters.present?
      # we build an array of searches to handle multiple named filters
      @search = []
      @filters.sort_by(&:priority).each do |filters|
        if filters.named_filter_documents.any?
          selected_documents = filters.named_filter_documents
          ref_docs = selected_documents.map(&:referenced_documents).map(&:ids).flatten
          # Sunspot reads with(:id, []) as any id, so a filter whose selected
          # documents reference none would list every document. It lists
          # none. See #194.
          next if ref_docs.empty?
        end
        search = Document.search do |query|
          query.fulltext filters.q
          query.with(:published, true)
          query.with(:id, ref_docs) if ref_docs
          query.with(:contributor_ids, filters.contributor.id) if filters.contributor

          query.with(:region_ids, filters.region.id) if filters.region && !filters.invert_region_id
          query.without(:region_ids, filters.region.id) if filters.region && filters.invert_region_id

          query.with(:language_id, filters.language.id) if filters.language
          query.with(:document_type_id, filters.document_type.id) if filters.document_type
          query.with(:theme_ids, filters.theme.id) if filters.theme
          query.with(:topic_ids, filters.topic.id) if filters.topic
          query.with(:id, filters.named_filter_additional_documents.map(&:id).flatten) if filters.named_filter_additional_documents.any?
          query.without(:id, filters.named_filter_excluded_documents.map(&:id).flatten) if filters.named_filter_excluded_documents.any?
          # As on the search page, the range applies only under a CE or AH
          # format, and both ends are kept. The bounds are times made of the
          # dates' numbers, as the search page's are, so they land where the
          # index put a document of the same numbers. A Date would skip the
          # days it cannot hold: the day after 1582/10/04 is the 15th.
          date_field = { 'ce' => :gregorian_date, 'ah' => :lunar_hijri_date }[filters.date_format]
          if date_field
            from, to = [filters.date_from, filters.date_to].map { |date| Time.utc(date.year, date.month, date.day) if date }
            query.with(date_field).greater_than_or_equal_to(from) if from
            query.with(date_field).less_than(to + 1.day) if to
          end
          query.order_by(:name)
        end
        @search.push(search)
      end
      # this was a little unusual as we were not just creating unions of different search terms, but unions of different searches. So, the following line is
      # unfortunately more complicated than would be desired
      named_results = @search.map(&:results).flatten.uniq
      @named_results = named_results.paginate :page => params[:page] || 1, :per_page => 5
    end
  end

  def fetch_data
    @project = Project.friendly.find params[:id]
    @languages = Language.rank(:sort_order)
    @languages = Language.rank(:sort_order)
    @contributors = User.joins(:documents).distinct
    @topics = Topic.all
    @themes = Theme.all
    @regions = Region.hash_tree
    @eras = Era.hash_tree
    @document_types = DocumentType.hash_tree
    @main_editors = @project.projects_users.where.not(project_role: ["Research Assistant", "Student Editor"])
    @acknowledged_users = @project.projects_users.where(project_role: "Research Assistant").or(@project.projects_users.where(project_role: "Student Editor"))
  end

  def allowed_to_view
    if current_user.nil?
      @project.published
    else
      @project.published || current_user.can_edit?(@project)
    end
  end

end
