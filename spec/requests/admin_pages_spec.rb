require 'rails_helper'

# The admin's index, new and edit pages. An Editor gets each page with its
# title and a link or form for the right record; an anonymous Reader is sent
# to the login page.
RSpec.describe 'Admin pages', type: :request do
  include_context 'fake dataset'

  before(:context) do
    Tag.create!(name: 'Example Tag')
    # Saved without validation: see spec/models/named_filter_spec.rb.
    NamedFilter.new(name: 'Example Filter', q: 'Example').save!(validate: false)
    Document.find_by!(title: 'Example Special Collections').update!(published: false)
    # An Editor who is not an admin edits only the accounts under them.
    User.find_by!(email: 'contributor@example.org')
        .update!(parent: User.find_by!(email: 'editor@example.org'))
  end

  let(:editor) { User.find_by!(email: 'editor@example.org') }

  # Each page: its path, its title, and a piece of HTML only that page has.
  # Procs run inside the example, where the seeded records exist.
  pages = [
    ['/admin/documents/published', 'Documents', -> { 'data-source="http://www.example.com/admin/documents/published.json"' }],
    ['/admin/documents/unpublished', 'Documents', -> { 'data-source="http://www.example.com/admin/documents/unpublished.json"' }],
    ['/admin/documents/new', 'New Documents', -> { 'action="/admin/documents"' }],
    [-> { "/admin/documents/#{Document.first.id}/edit" }, 'Edit Document',
     -> { %(/admin/documents/#{Document.first.id}") }]
  ]
  {
    'topics' => [Topic, 'Topics', 'New Topic', 'Edit Topic'],
    'themes' => [Theme, 'Themes', 'New Theme', 'Edit Theme'],
    'eras' => [Era, 'Empires & Eras', 'New Empire/Era', 'Edit Empire/Era'],
    'regions' => [Region, 'Geographic Regions', 'New Geographic Region', 'Edit Geographic Region'],
    'document-types' => [DocumentType, 'Document Types', 'New Document Type', 'Edit Document Type'],
    'reference-types' => [ReferenceType, 'Reference Types', 'New Reference Type', 'Edit Reference Type'],
    'languages' => [Language, 'Languages', 'New Language', 'Edit Language'],
    'tags' => [Tag, 'Tags', 'New Tag', 'Edit Tag'],
    'users' => [User, 'Manage Accounts', 'New Account', 'Edit Account'],
    'projects' => [Project, 'Projects', 'New Project', 'Edit Project'],
    'collaborators' => [Collaborator, 'Collaborators', 'New Collaborator', 'Edit Collaborator'],
    'named_filters' => [NamedFilter, 'Named Filters', 'New named filter', 'Edit named filter'],
    'miscs' => [Misc, 'Misc. Pages', 'New Misc. Page', 'Edit Misc. Page']
  }.each do |resource, (model, index_title, new_title, edit_title)|
    record = model == User ? -> { User.find_by!(email: 'contributor@example.org') } : -> { model.first }
    pages << ["/admin/#{resource}", index_title, -> { %(href="/admin/#{resource}/#{record.call.to_param}/edit") }]
    pages << ["/admin/#{resource}/new", new_title, -> { %(action="/admin/#{resource}") }]
    # The form posts to the record; some forms use a full URL.
    pages << [-> { "/admin/#{resource}/#{record.call.to_param}/edit" }, edit_title,
              -> { %(/admin/#{resource}/#{record.call.to_param}") }]
  end

  pages.each do |path, title, content|
    name = path.is_a?(Proc) ? "the #{title.downcase} page" : path

    it "renders #{name} for an Editor" do
      sign_in editor
      get(path.is_a?(Proc) ? path.call : path)
      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML(response.body).title).to eq "#{title} | SHARIAsource Admin"
      expect(response.body).to include(content.call)
    end

    it "sends an anonymous Reader from #{name} to the login page" do
      get(path.is_a?(Proc) ? path.call : path)
      expect(response).to redirect_to('/users/login')
    end
  end

  # The document tables load their rows from these. The rows come from
  # Solr, which the test run stubs, so only the database counts show.
  { 'published' => 5, 'unpublished' => 1 }.each do |list, count|
    it "lists #{list} documents for an Editor" do
      sign_in editor
      get "/admin/documents/#{list}.json"
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('iTotalRecords' => count, 'aaData' => [])
    end
  end

  describe '/sidekiq' do
    it 'sends an anonymous Reader to the login page' do
      get '/sidekiq'
      expect(response).to redirect_to('/users/login')
    end

    # Sidekiq 3.4's dashboard calls Redis#pipelined in a style the redis 5
    # gem on main no longer supports, so it answers 500. PR #78 moves to
    # Sidekiq 7, where this must pass.
    it 'shows the dashboard to an Editor' do
      pending('fails on main under Sidekiq 3; PR #78 fixes it') if Sidekiq::VERSION.to_i < 4
      sign_in editor
      get '/sidekiq'
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Dashboard')
    end
  end
end
