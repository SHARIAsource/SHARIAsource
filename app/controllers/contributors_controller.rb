class ContributorsController < ApplicationController
  def index
    @contributor_table = DocumentType.contributor_counts
  end

  def show
    @contributor = UserPresenter.new(User.find(params[:id]))
    @filters = SearchFilters.new contributor: [params[:id]], page: params[:page]
    @filters.q = ''
    @languages = Language.rank(:sort_order)
    @contributors = User.joins(:documents).distinct
    @topics = Topic.all
    @themes = Theme.all
    @regions = Region.hash_tree
    @eras = Era.hash_tree
    @document_types = DocumentType.hash_tree
    @documents_as_editor_ids = Document.joins(:editors)
                                       .merge(Editor.where(name: @contributor.name))
                                       .pluck(:id)

    # The documents that the writings under the contributor name reference.
    @documents_as_author_refs_ids = Document.joins(referencing_documents: :authors)
                                            .merge(Author.where(name: @contributor.name))
                                            .pluck(:id)
    @documents_as_author_ids = Document.joins(:authors)
                                       .merge(Author.where(name: @contributor.name))
                                       .pluck(:id)
    # Also the writings of the user's author record, which can have another name.
    @documents_as_author_ids += @contributor.author.document_ids if @contributor.author.present?
    @search = Document.search do |query|
      query.fulltext @filters.q
      query.with(:published, true)
      query.any_of do |querys|
        querys.with(:contributor_ids, @filters.contributor.first)
        querys.with(:id, @documents_as_editor_ids) if @documents_as_editor_ids.any?
        querys.with(:id, @documents_as_author_refs_ids) if @documents_as_author_refs_ids.any?
        querys.with(:id, @documents_as_author_ids) if @documents_as_author_ids.any?
      end
      query.paginate page: @filters.page, per_page: 20
    end
  end
end
