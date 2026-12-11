require 'rails_helper'

# The pages a Reader uses, requested once anonymously and once signed in as
# an Editor. Each check asserts the status, the page title and a piece of
# the page's own content. It also checks that the admin menu is there only
# for the Editor, so a request that loses the session fails as well.
RSpec.describe 'Public pages', type: :request do
  include_context 'fake dataset'

  let(:editor) { User.find_by!(email: 'editor@example.org') }
  let(:document) { Document.find_by!(title: 'Example Historical Primary Sources') }

  def expect_page(title, content)
    expect(response).to have_http_status(:ok)
    expect(Nokogiri::HTML(response.body).title).to eq title
    expect(response.body).to include(content)
    expect(response.body.include?('href="/admin/documents/published"')).to eq signed_in
  end

  # Puts the document's text behind a password.
  def protect(document)
    document.update!(use_content_password: true, content_password: 'invented',
                     body: Body.new(text: '<p>The protected text.</p>'))
  end

  { 'an anonymous Reader' => false, 'an Editor' => true }.each do |who, as_editor|
    context "as #{who}" do
      let(:signed_in) { as_editor }

      before { sign_in editor if as_editor }

      {
        '/' => ['SHARIAsource', 'Featured Documents'],
        '/index.html' => ['SHARIAsource', 'Featured Documents'],
        '/topics' => ['Topics & Themes | SHARIAsource', 'Administrative Law'],
        '/regions' => ['Geographic Regions | SHARIAsource', 'Afghanistan'],
        '/eras' => ['Empires & Eras | SHARIAsource', 'ʿAbbāsids'],
        '/document-types' => ['Document Types | SHARIAsource', 'Historical Primary Sources'],
        '/contributors' => ['Contributors | SHARIAsource', 'Example Editor'],
        '/about' => ['About SHARIAsource | SHARIAsource', 'Who We Are'],
        '/credits' => ['Credits | SHARIAsource', 'Islamic Philosophy Online'],
        '/resources' => ['Browse Projects & Special Collections | SHARIAsource', 'SPECIAL COLLECTIONS'],
        '/search' => ['Search | SHARIAsource', 'Advanced Search'],
        # The test run's Solr stub finds nothing; this checks the results
        # part of the page renders.
        '/search?q=Example' => ['Search | SHARIAsource', '0 results for &quot;Example&quot;'],
        '/search?q=Example&date_format=ah&date_from=1400/01/01&date_to=1440/12/30&sort=recent' =>
          ['Search | SHARIAsource', '0 results for &quot;Example&quot;']
      }.each do |path, (title, content)|
        it "renders #{path}" do
          get path
          expect_page title, content
        end
      end

      it 'renders a search filtered by every facet' do
        get '/search', params: {
          q: '', document_type: [document.document_type_id], language: [document.language_id],
          contributor: [editor.id], topic: [Topic.first.id], theme: [Theme.first.id],
          region: [Region.first.id], era: [Era.first.id], date_format: 'ce',
          date_from: '01/01/1900', date_to: '12/31/2020'
        }
        expect_page 'Search | SHARIAsource', '0 results'
      end

      it 'renders a document page' do
        get "/documents/#{document.id}"
        expect_page 'Example Historical Primary Sources | SHARIAsource', 'An invented document for testing.'
        expect(response.body.include?('Edit This Document')).to eq as_editor
      end

      it 'asks for the password of a protected document and hides its text' do
        protect document
        get "/documents/#{document.id}"
        expect_page 'Example Historical Primary Sources | SHARIAsource', 'A password is required to view this content'
        expect(response.body).not_to include('The protected text.')
      end

      # See #135: a first page without an image made the page answer 500.
      it 'renders a scan whose first page has no image' do
        document.update!(document_style: 'scan')
        document.pages.create!(number: 1)
        get "/documents/#{document.id}"
        expect_page 'Example Historical Primary Sources | SHARIAsource', 'An invented document for testing.'
        expect(Nokogiri::HTML(response.body).at_css('meta[property="og:image"]')).to be_nil

        # The preview uses the first image there is. Stored without a file,
        # which is enough to build the image's URL.
        second = document.pages.create!(number: 2)
        second.update_column(:image, 'page.jpg')
        get "/documents/#{document.id}"
        expect_page 'Example Historical Primary Sources | SHARIAsource', 'An invented document for testing.'
        og_image = Nokogiri::HTML(response.body).at_css('meta[property="og:image"]')['content']
        expect(og_image).to eq "http://www.example.com#{second.reload.image.url}"
      end

      it 'renders a contributor page' do
        get "/contributors/#{editor.id}"
        expect_page 'Example Editor | SHARIAsource', 'Example Editor, Editor, Example Library 1'
      end

      it 'renders a collaborator page when the collaborator has no image' do
        library = Collaborator.find_by!(name: 'Example Library 1')
        expect(library.image).to be_blank
        get "/collaborators/#{library.id}"
        expect_page 'Example Library 1 | SHARIAsource', '<h3>Contributors</h3>'
      end

      # See #102: an account with no value for disabled was left off.
      it "lists a collaborator's accounts on its page, but not a disabled one" do
        library = Collaborator.find_by!(name: 'Example Library 1')
        contributor = User.find_by!(email: 'contributor@example.org')
        expect(contributor.disabled).to be_nil
        create(:user, first_name: 'Example', last_name: 'Disabled', collaborator: library, disabled: true)
        get "/collaborators/#{library.id}"
        expect_page 'Example Library 1 | SHARIAsource', %(<a href="/contributors/#{contributor.id}">Example Contributor</a>)
        expect(response.body).not_to include('Example Disabled')
      end

      # See #84: one collaborator without an image made the list answer 500.
      it 'renders the collaborators page when a collaborator has no image' do
        expect(Collaborator.find_by!(name: 'Example Library 1').image).to be_blank
        # Stored without a file, which is enough to build the image's URL.
        with_image = Collaborator.find_by!(name: 'Example Library 2')
        with_image.update_column(:image, 'logo.png')
        get '/collaborators'
        expect_page 'Collaborators | SHARIAsource', 'Example Library 1'
        expect(response.body).to include(%(src="#{with_image.reload.image.corner_cut.url}"))
      end

      # See #100: a project without a description made the page answer 500.
      it 'renders a project page when the project has no description' do
        project = Project.find_by!(name: 'Example Project 1')
        expect(project.description).to be_nil
        get "/projects/#{project.slug}"
        expect_page 'Example Project 1 | SHARIAsource', 'Project Profile'
        expect(response.body).not_to include('Show More')
        expect(response.body.include?('Edit This Project')).to eq as_editor
      end

      it 'renders a project page filtered by a named filter' do
        project = Project.find_by!(name: 'Example Project 1')
        filter = NamedFilter.create!(name: 'Example Filter', q: 'Example', project: project)
        # The project page's filter boxes send the ids as a list.
        get "/projects/#{project.slug}", params: { named_filter_id: [filter.id] }
        expect_page 'Example Project 1 | SHARIAsource', 'Example Filter'
      end

      # See #101: the project page linked to this form in 2017, and it
      # answered 500 since. It now sends the visitor to the query form,
      # which the page's scripts expect.
      it 'sends a named filter in the path to the same filter in the query' do
        project = Project.find_by!(name: 'Example Project 1')
        filter = NamedFilter.create!(name: 'Example Filter', q: 'Example', project: project)
        get "/projects/#{project.slug}/#{filter.id}"
        expect(response).to have_http_status(:moved_permanently)
        expect(response).to redirect_to("/projects/#{project.slug}?named_filter_id%5B%5D=#{filter.id}")
        follow_redirect!
        expect_page 'Example Project 1 | SHARIAsource', 'Example Filter'
        expect(Nokogiri::HTML(response.body).at_css("#ss-cb-input-#{filter.id}")['checked']).to eq 'checked'
      end

      it 'shows an unpublished project by a filter path only to those who edit it' do
        project = Project.find_by!(name: 'Example Project 1')
        project.update!(published: false)
        filter = NamedFilter.create!(name: 'Example Filter', q: 'Example', project: project)
        get "/projects/#{project.slug}/#{filter.id}"
        follow_redirect!
        if as_editor
          expect_page 'Example Project 1 | SHARIAsource', 'Example Filter'
        else
          expect(response).to redirect_to('/')
        end
      end

      # Rails answers 404 for RecordNotFound; the specs raise it instead.
      it 'answers 404 for a named filter that does not exist' do
        project = Project.find_by!(name: 'Example Project 1')
        %w[0 none].each do |id|
          get "/projects/#{project.slug}/#{id}"
          expect { follow_redirect! }.to raise_error(ActiveRecord::RecordNotFound)
        end
        expect { get "/projects/#{project.slug}", params: { named_filter_id: ['0'] } }
          .to raise_error(ActiveRecord::RecordNotFound)
      end

      # The admin's quick-create box saves no search terms when its URL has
      # none.
      it 'renders a project page with a named filter that has no search terms' do
        project = Project.find_by!(name: 'Example Project 1')
        filter = NamedFilter.create!(name: 'Example Filter', q: nil, project: project)
        get "/projects/#{project.slug}"
        expect_page 'Example Project 1 | SHARIAsource', '0 results'
        get "/projects/#{project.slug}", params: { named_filter_id: [filter.id] }
        expect_page 'Example Project 1 | SHARIAsource', '0 results'
      end

      it 'serves the documents feed' do
        get '/documents.rss'
        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq 'application/rss+xml'
        expect(response.body).to include('<title>Example Historical Primary Sources</title>')
      end

      it 'answers the health check' do
        get '/healthz'
        expect(response).to have_http_status(:ok)
        expect(response.body).to eq 'ok'
      end

      it 'answers 404 for an unknown path' do
        get '/no-such-page'
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  context 'as an anonymous Reader' do
    let(:signed_in) { false }

    {
      '/users/login' => ['Login | SHARIAsource Admin', 'Sign in'],
      '/users/password/new' => ['Forgot Password | SHARIAsource', 'Forgot your password?'],
      '/users/password/edit?reset_password_token=invented' => ['Reset Password | SHARIAsource', 'Change your password']
    }.each do |path, (title, content)|
      it "renders #{path}" do
        get path
        expect_page title, content
      end
    end

    it 'sends the account page to the login page' do
      get '/users/edit'
      expect(response).to redirect_to('/users/login')
    end

    # See #167: the names linked to /users/:id, which has no page.
    it "links each person's name on the home page and a project page to a page that answers", :aggregate_failures do
      contributor = User.find_by!(email: 'contributor@example.org')
      # An editor of two projects who has contributed no documents.
      newcomer = create(:user, first_name: 'Example', last_name: 'Newcomer')
      Project.where(featured_position: [1, 2]).each do |project|
        ProjectsUser.create!(project: project, user: newcomer, project_role: 'Editor', sort_order: 2)
        ProjectsUser.create!(project: project, user: contributor, project_role: 'Research Assistant', sort_order: 1)
      end
      # A document's editor is a name with no account behind it.
      Document.find_by!(featured_position: 2).editors << Editor.create!(name: 'Example Text Editor')
      people = [editor, contributor, newcomer].index_by(&:name)

      links = []
      get '/'
      home_links = Nokogiri::HTML(response.body).css('.home-block a')
      expect(response.body).to include('Example Text Editor')
      expect(home_links.map(&:text)).not_to include('Example Text Editor')
      links += home_links.select { |a| people.key?(a.text) }
      get "/projects/#{Project.find_by!(featured_position: 1).slug}"
      links += Nokogiri::HTML(response.body).css('.project-user-data a').select { |a| people.key?(a.text) }
      expect(links.map(&:text).uniq).to match_array people.keys

      links.uniq { |a| a['href'] }.each do |a|
        get a['href']
        expect_page "#{a.text} | SHARIAsource", a.text
      end
      expect(links.map { |a| a['href'] }.uniq).to match_array people.values.map { |person| "/contributors/#{person.id}" }
    end

    # The values selected in the date format list of the page's sidebar.
    def selected_date_format(path)
      get path
      expect(response).to have_http_status(:ok)
      Nokogiri::HTML(response.body).css('select[name=date_format] option[selected]').map { |option| option['value'] }
    end

    # See #174: on a project page the list showed the last named filter's
    # stored format, usually blank, which is All. The project page's checks
    # are in the next example, skipped until #173. Here the contributor
    # page takes their place.
    it 'starts the sidebar date format on CE, unless the address names one' do
      contributor = User.find_by!(email: 'contributor@example.org')
      ['/search?q=', "/contributors/#{contributor.id}"].each do |path|
        expect(selected_date_format(path)).to eq(['ce']), path
      end
      ['/search?q=&', "/contributors/#{contributor.id}?"].each do |path|
        expect(selected_date_format("#{path}date_format=ah")).to eq(['ah']), path
        expect(selected_date_format("#{path}date_format=")).to eq(['']), path
      end
    end

    it "starts a project sidebar's date format on CE, not on its named filter's",
       skip: 'Project pages hide the search sidebar until #173 brings it back.' do
      project = Project.find_by!(name: 'Example Project 1')
      NamedFilter.create!(name: 'Example Filter', q: 'Example', project: project, date_format: 'ah')
      path = "/projects/#{project.slug}"
      expect(selected_date_format(path)).to eq ['ce']
      expect(selected_date_format("#{path}?date_format=ah")).to eq ['ah']
      expect(selected_date_format("#{path}?date_format=")).to eq ['']
    end

    # See #207: the links reached the chart as "&amp;". Its data is JSON
    # now, which a name cannot break out of.
    it 'gives the topics chart its names and links as written' do
      topic = Topic.find_by!(name: 'Administrative Law')
      topic.update!(name: %q{</script><b>"Law's" & Order</b>})
      get '/topics'
      script = Nokogiri::HTML(response.body).css('script').map(&:text).find { |s| s.include?('#topic-viz') }
      chart = JSON.parse(script[/CreateViz\((.*), "#topic-viz"\);/, 1])
      expect(chart['children'].first).to include('name' => topic.name, 'searchLink' => "/search?q=&topic%5B%5D=#{topic.id}")
      # A circle for each document type with documents, and none for a topic without.
      expect(chart['children'].first['children'].map { |leaf| leaf['size'] }).to eq [1] * 6
      expect(chart['children'].second['children']).to eq []
    end

    # Tag suggestions were removed. See #89.
    it 'shows no tag suggestion form on a document page' do
      get "/documents/#{document.id}"
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('Suggest More Tags')
      expect(response.body).not_to include('tag-suggestion')
    end

    # Rails answers 404 for a path with no route; the specs raise it instead.
    it 'has no address for tag suggestions' do
      expect { post "/documents/#{document.id}/tag-suggestions", params: { tag_suggestion: { tags: 'one, two' } } }
        .to raise_error(ActionController::RoutingError)
    end
  end

  context 'as an Editor' do
    let(:signed_in) { true }

    before { sign_in editor }

    it 'renders the account page' do
      get '/users/edit'
      expect_page 'Edit Account | SHARIAsource Admin', 'Edit Account for Example Editor'
    end

    it 'sends the login page home' do
      get '/users/login'
      expect(response).to redirect_to('/')
    end
  end

  context 'signed in as a contributor who is not an Editor' do
    let(:signed_in) { true }
    let(:contributor) { User.find_by!(email: 'contributor@example.org') }

    it 'renders a document they contributed' do
      sign_in contributor
      own = Document.find_by!(title: 'Example Contemporary Primary Sources')
      get "/documents/#{own.id}"
      expect_page 'Example Contemporary Primary Sources | SHARIAsource', 'An invented document for testing.'
      expect(response.body).to include('Edit This Document')
    end

    it 'renders a published document they did not contribute' do
      sign_in contributor
      get "/documents/#{document.id}"
      expect_page 'Example Historical Primary Sources | SHARIAsource', 'An invented document for testing.'
      expect(response.body).not_to include('Edit This Document')
    end

    it 'asks for the password of a protected document and hides its text' do
      protect document
      sign_in contributor
      get "/documents/#{document.id}"
      expect_page 'Example Historical Primary Sources | SHARIAsource', 'A password is required to view this content'
      expect(response.body).not_to include('The protected text.')
    end
  end
end
