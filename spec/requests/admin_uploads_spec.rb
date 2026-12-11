require 'rails_helper'
require 'sidekiq/api'

ghostscript = system('gs', '--version', out: File::NULL, err: File::NULL)

# Files sent through the admin's forms, as an Editor. Each example checks
# what the upload stored, under CarrierWave's test root in tmp/test-uploads.
RSpec.describe 'Admin uploads', type: :request do
  include_context 'fake dataset'

  let(:editor) { User.find_by!(email: 'editor@example.org') }
  # 64 by 40 pixels of one blue.
  let(:image) { Rails.root.join('spec', 'fixtures', 'files', 'tiny.png') }

  before { sign_in editor }
  after { FileUtils.rm_rf(CarrierWave::Uploader::Base.root) }

  def upload(path, type)
    Rack::Test::UploadedFile.new(path, type)
  end

  # The bytes of a stored file, which must be under the test root.
  def stored(file)
    expect(file.path).to start_with(Rails.root.join('tmp', 'test-uploads').to_s)
    File.binread(file.path)
  end

  describe "a document's PDF", skip: !ghostscript && 'Ghostscript is not installed, so ImageMagick cannot read a PDF' do
    # Three 200 by 100 point pages.
    let(:pdf) { Rails.root.join('spec', 'fixtures', 'files', 'three-pages.pdf') }

    # Test runs turn CarrierWave processing off, but a page cannot be saved
    # without the dimensions that processing records.
    around do |example|
      PageImageUploader.enable_processing = true
      example.run
    ensure
      PageImageUploader.enable_processing = false
    end

    it 'is stored, queues the job that makes its pages, and has pages once the job runs' do
      post '/admin/documents', params: {
        create_and_edit: 'Save and edit',
        document: {
          title: 'Example Scan', document_style: 'scan', document_type_id: DocumentType.first.id.to_s,
          language_id: Language.first.id.to_s, reference_type_id: ReferenceType.first.id.to_s,
          contributor_ids: [editor.id.to_s], content_password: '', pdf: upload(pdf, 'application/pdf')
        }
      }
      document = Document.find_by!(title: 'Example Scan')
      expect(response).to redirect_to("/admin/documents/#{document.id}/edit")
      expect(stored(document.pdf)).to eq File.binread(pdf)
      expect(document.processing_pdf).to be true

      # Nothing works the queue in a test run, so the job waits in Redis.
      job = Sidekiq::Queue.new.find { |queued| queued.klass == 'RegeneratePdfWorker' && queued.args == [document.id, false] }
      expect(job).not_to be_nil
      job.delete

      RegeneratePdfWorker.new.perform(document.id, false)
      document.reload
      expect(document.processing_pdf).to be false
      expect(document.pages.map(&:number)).to eq [1, 2, 3]
      document.pages.each { |page| expect(File).to exist(page.image.path) }
    end
  end

  describe 'a collaborator image' do
    around do |example|
      CollaboratorImageUploader.enable_processing = true
      example.run
    ensure
      CollaboratorImageUploader.enable_processing = false
    end

    it 'is stored with a 640 by 400 copy that has its corners cut off' do
      post '/admin/collaborators', params: {
        collaborator: { name: 'Example Library 4', url: '', featured_library_position: '', description: '',
                        image: upload(image, 'image/png') }
      }
      expect(response).to redirect_to('/admin/collaborators')
      collaborator = Collaborator.find_by!(name: 'Example Library 4')
      expect(stored(collaborator.image)).to eq File.binread(image)

      cut = Magick::Image.from_blob(stored(collaborator.image.corner_cut)).first
      expect([cut.columns, cut.rows]).to eq [640, 400]
      # Clear at the corner, solid in the middle.
      expect(cut.export_pixels(0, 0, 1, 1, 'A')).to eq [0]
      expect(cut.export_pixels(320, 200, 1, 1, 'A')).to eq [Magick::QuantumRange]
    end
  end

  it 'stores a project photo' do
    post '/admin/projects', params: {
      project: { name: 'Example Project 4', slug: 'example-project-four', description: '', attribution: '',
                 published: '0', user_ids: [''], scale_photo: '0', photo: upload(image, 'image/png'), photo_cache: '' }
    }
    expect(response).to redirect_to('/admin/projects/example-project-four/edit')
    expect(stored(Project.find_by!(slug: 'example-project-four').photo)).to eq File.binread(image)
  end

  it 'stores a user avatar' do
    post '/admin/users', params: {
      user: { email: 'new-account@example.org', first_name: 'Example', last_name: 'Newcomer', author_id: '',
              collaborator_id: Collaborator.first.id.to_s, parent_id: editor.id.to_s, role_id: editor.role_id.to_s,
              avatar: upload(image, 'image/png'), avatar_cache: '' }
    }
    expect(response).to redirect_to('/admin/users')
    expect(stored(User.find_by!(email: 'new-account@example.org').avatar)).to eq File.binread(image)
  end

  # Each image field asks the browser for the types its uploader takes.
  # See #165.
  %w(/admin/collaborators/new /admin/projects/new /admin/users/new).each do |path|
    it "asks for png, jpeg and gif images on #{path}" do
      get path
      accept = Nokogiri::HTML(response.body).css('input[type=file]').map { |input| input['accept'] }
      expect(accept).to eq ['image/png,image/jpeg,image/gif']
    end
  end

  # The upload widget on the page, collaborator, account and document
  # forms posts each file with the page's CSRF token and the form's
  # attached_file_token. A record that is not saved yet claims the files
  # with that token when it is saved.
  describe 'an attached file' do
    # Posts a file as the widget on a new record's form does.
    def attach(type, token)
      post "/admin/attached_files?type=#{type}", params: {
        authenticity_token: 'example-csrf-token', token: token, name: 'tiny.png', file: upload(image, 'image/png')
      }
      expect(response).to have_http_status(:ok)
    end

    # The token in the form's hidden field. The document form has two
    # upload boxes, which share it.
    def form_token
      tokens = Nokogiri::HTML(response.body).css('input[name=attached_file_token]').map { |input| input['value'] }
      expect(tokens.uniq.size).to eq 1
      tokens.first
    end

    def expect_attached(record)
      attached = record.attached_files.to_a
      expect(attached.size).to eq 1
      expect(stored(attached.first.file)).to eq File.binread(image)
    end

    it 'is attached to a saved record' do
      page = Misc.find_by!(slug: 'about')
      post "/admin/attached_files?id=#{page.id}&type=Misc", params: {
        authenticity_token: 'example-token', token: 'example-token', name: 'tiny.png', file: upload(image, 'image/png')
      }
      expect(response).to have_http_status(:ok)
      attached = page.attached_files.last
      expect(stored(attached.file)).to eq File.binread(image)
      expect(response.body).to include(attached.file.url)
    end

    # The upload box shows the reason to the user. See #164.
    it 'answers a refused file with a 422 and a reason that names the allowed types' do
      page = Misc.find_by!(slug: 'about')
      notes = Rack::Test::UploadedFile.new(StringIO.new('Invented notes.'), 'text/plain', original_filename: 'notes.txt')
      expect do
        post "/admin/attached_files?id=#{page.id}&type=Misc", params: {
          authenticity_token: 'example-token', token: 'example-token', name: 'notes.txt', file: notes
        }
      end.not_to change(AttachedFile, :count)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.media_type).to eq 'text/plain'
      expect(response.body).to eq 'File You are not allowed to upload "txt" files, allowed types: png, jpg, jpeg, gif'
    end

    # The account form opens for an admin, and for an Editor only when the
    # account is under them and is not an admin's. Its upload box follows
    # the same rule.
    context 'for a saved account' do
      let(:under) { create(:user, parent: editor) }
      let(:outside) { create(:user) }

      def attach_to(account)
        post "/admin/attached_files?id=#{account.id}&type=User", params: {
          authenticity_token: 'example-token', token: 'example-token', name: 'tiny.png', file: upload(image, 'image/png')
        }
      end

      # The upload box shows the text of a 422.
      def expect_refused(account)
        expect { attach_to account }.not_to change(AttachedFile, :count)
        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.media_type).to eq 'text/plain'
        expect(response.body).to eq 'You may not attach files to this account.'
      end

      it 'is attached to an account under the Editor' do
        attach_to under
        expect(response).to have_http_status(:ok)
        expect_attached under
      end

      it 'is refused for an account that is not under the Editor' do
        expect_refused outside
      end

      it "is refused for the Editor's own account, which the account form does not open for them" do
        get "/admin/users/#{editor.id}/edit"
        expect(response).to redirect_to('/admin/users')
        expect_refused editor
      end

      it "is refused for an admin's account under the Editor" do
        expect_refused create(:user, parent: editor, is_admin: true)
      end

      it 'is attached to any account by an Editor who is also an admin' do
        editor.update!(is_admin: true)
        [outside, create(:user, parent: editor, is_admin: true)].each do |account|
          attach_to account
          expect(response).to have_http_status(:ok)
          expect_attached account
        end
      end
    end

    # Only the upload is routed. Any other request for the address falls
    # through to the Misc. pages, which answer 404. See #190.
    it 'has no list at its address' do
      page = Misc.find_by!(slug: 'about')
      get "/admin/attached_files?id=#{page.id}&type=Misc"
      expect(response).to have_http_status(:not_found)
    end

    # Each form with the upload box on its new page: its path, the fields
    # it sends, a change that makes the save fail, and the saved record.
    # See #141.
    {
      'page' => ['/admin/miscs', Misc, -> { { title: 'Example Page', slug: 'example-page', body: '' } },
                 { slug: 'media-page' }, -> { Misc.find_by!(slug: 'example-page') }],
      'collaborator' => ['/admin/collaborators', Collaborator,
                         -> { { name: 'Example Library 4', url: '', featured_library_position: '', description: '' } },
                         { name: '' }, -> { Collaborator.find_by!(name: 'Example Library 4') }],
      'account' => ['/admin/users', User, lambda {
        { email: 'new-account@example.org', first_name: 'Example', last_name: 'Newcomer', author_id: '',
          collaborator_id: Collaborator.first.id.to_s, parent_id: editor.id.to_s, role_id: editor.role_id.to_s,
          avatar_cache: '', about: '' }
      }, { last_name: '' }, -> { User.find_by!(email: 'new-account@example.org') }],
      'document' => ['/admin/documents', Document, lambda {
        { title: 'Example Document', document_style: 'noscan', document_type_id: DocumentType.first.id.to_s,
          language_id: Language.first.id.to_s, reference_type_id: ReferenceType.first.id.to_s,
          contributor_ids: [editor.id.to_s], content_password: '', body_attributes: { text: '' } }
      }, { title: '' }, -> { Document.find_by!(title: 'Example Document') }]
    }.each do |name, (path, model, fields, failing, saved)|
      context "on the new #{name} form" do
        let(:key) { model.model_name.param_key }
        # Inside the example, where the seeded records exist.
        let(:sent) { instance_exec(&fields) }

        it "is claimed by the #{name} when it is saved" do
          get "#{path}/new"
          token = form_token
          attach model.name, token
          post path, params: { key => sent, attached_file_token: token }
          expect(response).to have_http_status(:redirect)
          expect_attached saved.call
        end

        it "is claimed by the #{name} when the form is saved again after a save that fails" do
          get "#{path}/new"
          token = form_token
          attach model.name, token
          post path, params: { key => sent.merge(failing), attached_file_token: token }
          expect(response).to have_http_status(:ok)
          # The form shown again keeps the token and lists the file.
          expect(form_token).to eq token
          expect(response.body).to include(AttachedFile.find_by!(token: token).file.url)
          post path, params: { key => sent, attached_file_token: form_token }
          expect(response).to have_http_status(:redirect)
          expect_attached saved.call
        end
      end
    end

    # The accounts controller refuses an author before it reaches the
    # save. The form it shows again keeps the form's files all the same.
    it 'is claimed by the account when the form is saved again after its author is refused' do
      author = Author.find_by!(name: 'Example Author')
      # Linked to an account that is not under the Editor.
      author.update!(user: create(:user))
      sent = { email: 'new-account@example.org', first_name: 'Example', last_name: 'Newcomer',
               author_id: author.id.to_s, collaborator_id: Collaborator.first.id.to_s, parent_id: editor.id.to_s,
               role_id: editor.role_id.to_s, avatar_cache: '', about: '' }
      get '/admin/users/new'
      token = form_token
      attach 'User', token
      post '/admin/users', params: { user: sent, attached_file_token: token }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('That author is linked to an account you may not edit.')
      expect(form_token).to eq token
      expect(response.body).to include(AttachedFile.find_by!(token: token).file.url)

      post '/admin/users', params: { user: sent.merge(author_id: ''), attached_file_token: form_token }
      expect(response).to have_http_status(:redirect)
      expect_attached User.find_by!(email: 'new-account@example.org')
    end

    it "is claimed only by its uploader, even when another user sends its token" do
      other = create(:user, is_editor: true, accepted_terms: true)
      sign_in other
      attach 'Misc', 'example-token'
      sign_in editor
      attach 'Misc', 'example-token'
      # The form's file list shows the editor's file alone.
      expect(Nokogiri::HTML(response.body).css('.attached_files img').size).to eq 1
      post '/admin/miscs', params: {
        misc: { title: 'Example Page', slug: 'example-page', body: '' }, attached_file_token: 'example-token'
      }
      expect(Misc.find_by!(slug: 'example-page').attached_files.map(&:user)).to eq [editor]
      expect(AttachedFile.where(token: 'example-token').map(&:user)).to eq [other]
    end

    # The form shown again puts the token it was sent into its page, so it
    # keeps only a token of the shape it makes, and makes a new one for
    # anything else.
    it 'gives the form shown again a new token when the token sent has another shape' do
      [%(x' "</script>\nexample-hostile), %w[example-hostile example-token], { a: 'example-hostile' }].each do |sent|
        post '/admin/miscs', params: {
          misc: { title: 'Example Page', slug: 'media-page', body: '' }, attached_file_token: sent
        }
        expect(response).to have_http_status(:ok)
        expect(form_token).to match(/\A[\w-]{32}\z/)
        expect(response.body).not_to include('example-hostile')
      end
    end

    it 'claims nothing with a token that is not a string' do
      attach 'Misc', 'example-token'
      post '/admin/miscs', params: {
        misc: { title: 'Example Page', slug: 'example-page', body: '' }, attached_file_token: %w[example-token]
      }
      expect(Misc.find_by!(slug: 'example-page').attached_files).to be_empty
    end

    # Only an Editor may upload, so only an Editor gets the upload box. The
    # files already attached to the record still show. See #156.
    context 'box' do
      let(:contributor) { User.find_by!(email: 'contributor@example.org') }
      let(:admin) { create(:user, is_admin: true, accepted_terms: true) }
      # A document with the seeded Contributor among its contributors.
      let(:document) { Document.find_by!(title: 'Example Contemporary Primary Sources') }
      let!(:attached) { AttachedFile.create!(user: editor, attachable: document, file: upload(image, 'image/png')) }
      let(:forms) do
        { contributor => ['/admin/documents/new', "/admin/documents/#{document.id}/edit"], admin => ['/admin/miscs/new'] }
      end

      before { contributor.update!(accepted_terms: true) }

      def open_form(path)
        get path
        expect(response).to have_http_status(:ok)
        Nokogiri::HTML(response.body)
      end

      it 'is left off the forms of a user who is not an Editor' do
        forms.each do |user, paths|
          expect(user.is_editor).to be false
          sign_in user
          paths.each do |path|
            form = open_form(path)
            expect(form.css('.uploader, input[name=attached_file_token], script:contains("plupload")')).to be_empty, path
            expect(form.css('.file-list')).not_to be_empty, path
          end
        end
      end

      it 'leaves the files attached to a document listed for a user who is not an Editor' do
        sign_in contributor
        open_form "/admin/documents/#{document.id}/edit"
        expect(response.body).to include(attached.file.url)
      end

      it 'is on the same forms for an Editor' do
        forms.values.flatten.each do |path|
          form = open_form(path)
          expect(form.css('.uploader')).not_to be_empty, path
          expect(form.css('script:contains("plupload")')).not_to be_empty, path
        end
      end
    end
  end
end
