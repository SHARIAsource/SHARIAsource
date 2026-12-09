require 'rails_helper'

ghostscript = system('gs', '--version', out: File::NULL, err: File::NULL)

# The PDF pipeline as production runs it: saving a scan with a PDF queues
# RegeneratePdfWorker, and the worker turns each page into an image. The
# worker runs inline here.
RSpec.describe 'PDF pipeline', type: :request,
  skip: !ghostscript && 'Ghostscript is not installed, so ImageMagick cannot read a PDF' do
  # Three 200 by 100 point pages, one line of text each, written by hand.
  let(:pdf) { Rails.root.join('spec', 'fixtures', 'files', 'three-pages.pdf') }
  let(:document) do
    create(:document, document_style: 'scan', published: true, pdf: File.open(pdf))
  end

  # Test runs turn CarrierWave processing off, but a page cannot be saved
  # without the dimensions that processing records.
  around do |example|
    PageImageUploader.enable_processing = true
    example.run
  ensure
    PageImageUploader.enable_processing = false
  end

  after do
    document.pages.each { |page| FileUtils.rm_rf(File.dirname(page.image.path)) }
    FileUtils.rm_rf(File.dirname(document.pdf.path))
  end

  it 'turns each page into an image that the document page and the feed show' do
    RegeneratePdfWorker.new.perform(document.id, false)
    document.reload

    expect(document.processing_pdf).to be false
    expect(document.pages.map(&:number)).to eq [1, 2, 3]
    document.pages.each do |page|
      expect(File).to exist(page.image.path)
      expect(File).to exist(page.image.thumb.path)
      # 200 by 100 points read at 300 dpi.
      expect([page.width, page.height]).to eq [833, 417]
    end

    get "/documents/#{document.id}"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(document.pages.first.image.url)

    get '/documents.rss'
    expect(response).to have_http_status(:ok)
    document.pages.each { |page| expect(response.body).to include(page.image.thumb.url) }

    get "/documents/#{document.id}/download"
    expect(response).to have_http_status(:ok)
    expect(response.body).to eq File.binread(pdf)
  end
end
