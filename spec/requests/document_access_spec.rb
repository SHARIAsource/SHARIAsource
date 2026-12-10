require 'rails_helper'

# Who gets a document's PDF, and its text through the password form. The
# document page itself is in public_pages_spec.rb.
RSpec.describe 'Document access', type: :request do
  include_context 'fake dataset'

  let(:editor) { User.find_by!(email: 'editor@example.org') }
  let(:contributor) { User.find_by!(email: 'contributor@example.org') }
  let(:owner) { create(:user) }
  # The contributor contributed it and the owner uploaded it, so the
  # Editor, the owner and the contributor each get in by their own rule.
  let(:document) { Document.find_by!(title: 'Example Contemporary Primary Sources') }

  before { document.update!(user: owner) }

  describe 'the PDF' do
    let(:pdf) { Rails.root.join('spec', 'fixtures', 'files', 'three-pages.pdf') }

    before do
      # Saving a PDF queues the job that makes its pages. None is wanted here.
      allow(RegeneratePdfWorker).to receive(:perform_async)
      document.update!(pdf: Rack::Test::UploadedFile.new(pdf, 'application/pdf'))
    end

    after { FileUtils.rm_rf(CarrierWave::Uploader::Base.root) }

    def expect_pdf
      expect(response).to have_http_status(:ok)
      expect(response.body).to eq File.binread(pdf)
    end

    {
      'a signed-out Reader' => [-> {}, false],
      'a signed-in user who did not contribute it' => [-> { create(:user) }, false],
      'an Editor' => [-> { editor }, true],
      'its owner' => [-> { owner }, true],
      'its contributor' => [-> { contributor }, true]
    }.each do |who, (reader, allowed)|
      it "#{allowed ? 'sends' : 'refuses'} the PDF of an unpublished document to #{who}" do
        document.update!(published: false)
        user = instance_exec(&reader)
        sign_in user if user
        get "/documents/#{document.id}/download"
        if allowed
          expect_pdf
        else
          expect(response).to redirect_to('/users/login')
        end
      end
    end

    it 'sends the PDF of a published document to a signed-out Reader' do
      get "/documents/#{document.id}/download"
      expect_pdf
    end

    it 'refuses the PDF of a document behind a password, even to an Editor' do
      document.update!(use_content_password: true, content_password: 'invented')
      get "/documents/#{document.id}"
      expect(response.body).not_to include('Download This Document')
      get "/documents/#{document.id}/download"
      expect(response).to have_http_status(:forbidden)

      sign_in editor
      get "/documents/#{document.id}/download"
      expect(response).to have_http_status(:forbidden)
    end

    it 'answers 404 for a document with no PDF' do
      get "/documents/#{Document.find_by!(title: 'Example Historical Primary Sources').id}/download"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'the text behind a password' do
    before do
      document.update!(use_content_password: true, content_password: 'invented',
                       body: Body.new(text: '<p>The protected text.</p>'))
    end

    # As the password form on the document page sends it.
    def send_password(params)
      post "/documents/#{document.id}/secure_content.html", params: params
    end

    it 'is sent for the right password' do
      send_password password: { content_password: 'invented' }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('The protected text.')
    end

    it 'is refused for a wrong password' do
      send_password password: { content_password: 'wrong' }
      expect(response).to have_http_status(:forbidden)
      expect(response.body).not_to include('The protected text.')
    end

    it 'is refused when no password is sent' do
      send_password({})
      expect(response).to have_http_status(:forbidden)
    end

    it 'is refused for an unpublished document to a signed-out Reader, even with the right password' do
      document.update!(published: false)
      send_password password: { content_password: 'invented' }
      expect(response).to have_http_status(:forbidden)
      expect(response.body).not_to include('The protected text.')
    end

    it 'is sent for an unpublished document to its contributor with the right password' do
      document.update!(published: false)
      sign_in contributor
      send_password password: { content_password: 'invented' }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('The protected text.')
    end

    it 'is sent for an unpublished document to an Editor with the right password' do
      document.update!(published: false)
      sign_in editor
      send_password password: { content_password: 'invented' }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('The protected text.')
    end

    it 'is refused for an unpublished document to a signed-in user who did not contribute it, even with the right password' do
      document.update!(published: false)
      sign_in create(:user)
      send_password password: { content_password: 'invented' }
      expect(response).to have_http_status(:forbidden)
      expect(response.body).not_to include('The protected text.')
    end

    it 'is refused for an unpublished document that has no password, when no password is sent' do
      document.update!(published: false, use_content_password: false, content_password: nil)
      send_password password: { other: '' }
      expect(response).to have_http_status(:forbidden)
      expect(response.body).not_to include('The protected text.')
    end

    # The admin form saves '' for a document with no password.
    it 'is refused for a published document that has no password, when a blank password is sent' do
      document.update!(use_content_password: false, content_password: '')
      send_password password: { content_password: '' }
      expect(response).to have_http_status(:forbidden)
    end
  end
end
