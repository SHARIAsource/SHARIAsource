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

  # The upload widget on the page, collaborator, account and document
  # forms posts each file with the form's CSRF token. A record that is not
  # saved yet claims the files with that token when it is saved.
  describe 'an attached file' do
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

    it 'is claimed by a new record when it is saved' do
      post '/admin/attached_files?type=Misc', params: {
        authenticity_token: 'example-token', token: 'example-token', name: 'tiny.png', file: upload(image, 'image/png')
      }
      expect(response).to have_http_status(:ok)
      post '/admin/miscs', params: {
        authenticity_token: 'example-token', misc: { title: 'Example Page', slug: 'example-page', body: '' }
      }
      attached = Misc.find_by!(slug: 'example-page').attached_files.to_a
      expect(attached.size).to eq 1
      expect(stored(attached.first.file)).to eq File.binread(image)
    end

    it 'is claimed by a new document when it is saved' do
      post '/admin/attached_files?type=Document', params: {
        authenticity_token: 'example-token', token: 'example-token', name: 'tiny.png', file: upload(image, 'image/png')
      }
      expect(response).to have_http_status(:ok)
      post '/admin/documents', params: {
        authenticity_token: 'example-token',
        document: {
          title: 'Example Document', document_style: 'noscan', document_type_id: DocumentType.first.id.to_s,
          language_id: Language.first.id.to_s, reference_type_id: ReferenceType.first.id.to_s,
          contributor_ids: [editor.id.to_s], content_password: '', body_attributes: { text: '' }
        }
      }
      attached = Document.find_by!(title: 'Example Document').attached_files.to_a
      expect(attached.size).to eq 1
      expect(stored(attached.first.file)).to eq File.binread(image)
    end
  end
end
