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

      it 'renders a project page' do
        project = Project.find_by!(name: 'Example Project 1')
        # The seeds leave the description nil; the admin form saves "".
        project.update!(description: '<p>An invented project.</p>')
        get "/projects/#{project.slug}"
        expect_page 'Example Project 1 | SHARIAsource', 'An invented project.'
        expect(response.body.include?('Edit This Project')).to eq as_editor
      end

      it 'renders a project page filtered by a named filter' do
        project = Project.find_by!(name: 'Example Project 1')
        project.update!(description: '<p>An invented project.</p>')
        # Saved without validation: see spec/models/named_filter_spec.rb.
        filter = NamedFilter.new(name: 'Example Filter', q: 'Example', project: project)
        filter.save!(validate: false)
        # The project page's filter boxes send the ids as a list.
        get "/projects/#{project.slug}", params: { named_filter_id: [filter.id] }
        expect_page 'Example Project 1 | SHARIAsource', 'Example Filter'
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
      '/users/signup' => ['Signup | SHARIAsource Admin', 'Sign up'],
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

    it 'suggests tags for a document' do
      pending('fails on main, see #89')
      post "/documents/#{document.id}/tag-suggestions", params: { tag_suggestion: { tags: 'one, two' } }
      expect(response).to redirect_to("/documents/#{document.id}")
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
