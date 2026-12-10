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

  after { FileUtils.rm_rf(CarrierWave::Uploader::Base.root) }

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

  # A rebuild that fails partway must leave the pages it was to replace:
  # their rows, their text and their image files, and no files of its own.
  # The error still reaches Sidekiq, and the document is no longer shown as
  # being processed. See #92.
  context 'when a rebuild fails' do
    def snapshot
      document.reload.pages.map { |page| [page.id, page.number, page.body.text, page.image.path, page.image.thumb.path] }
    end

    def page_files
      Dir.glob(File.join(CarrierWave::Uploader::Base.root, 'uploads', 'page', '**', '*')).select { |path| File.file?(path) }
    end

    def expect_old_pages_kept
      aggregate_failures do
        expect(document.reload.processing_pdf).to be false
        expect(snapshot).to eq @pages
        expect(page_files).to match_array(@pages.flat_map { |page| page.last(2) })
      end
    end

    before do
      RegeneratePdfWorker.new.perform(document.id, false)
      document.update_column(:processing_pdf, true)
      @pages = snapshot
    end

    it 'keeps the old pages when a step on a later page raises' do
      allow(Document).to receive(:find_by_id).with(document.id).and_return(document)
      calls = 0
      allow(document).to receive(:build_text_by_hybrid) { (calls += 1) < 2 ? 'Read by OCR.' : raise('OCR failed') }
      expect { RegeneratePdfWorker.new.perform(document.id, true) }.to raise_error('OCR failed')
      expect(calls).to eq 2
      expect_old_pages_kept
    end

    it 'keeps the old pages when the document cannot be saved at the end' do
      # A document saved before a validation was added can fail it now.
      document.update_column(:title, '')
      expect { RegeneratePdfWorker.new.perform(document.id, false) }.to raise_error(ActiveRecord::RecordInvalid)
      expect_old_pages_kept
    end
  end
end
