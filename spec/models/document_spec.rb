require 'rails_helper'

describe Document do
  it { should validate_presence_of :title }
  it { should validate_presence_of :contributors }
  it { should validate_presence_of :document_type_id }
  it { should validate_presence_of :language_id }
  it { should validate_inclusion_of(:document_style).in_array(
    %w(scan noscan scannotext)
  ).with_message('Must be scan w/ text, scan w/o text, or no-scan') }
  it { should validate_numericality_of :popular_count }
  it { should validate_numericality_of(:gregorian_year).allow_nil }
  it { should validate_numericality_of(:gregorian_month).allow_nil }
  it { should validate_numericality_of(:gregorian_day).allow_nil }
  it { should validate_inclusion_of(:featured_position)
    .in_range(1..3)
    .with_message('Must be between 1 and 3') }

  it { should respond_to :pdf }
  it { should respond_to :gregorian_date }
  it { should respond_to :lunar_hijri_date }
  it { should respond_to :lunar_hijri_year }
  it { should respond_to :lunar_hijri_month }
  it { should respond_to :lunar_hijri_day }
  it { should respond_to :source_name }
  it { should respond_to :source_url }
  it { should respond_to :authors }
  it { should respond_to :translators }
  it { should respond_to :editors }
  it { should respond_to :publisher }
  it { should respond_to :publisher_location }
  it { should respond_to :volume_count }
  it { should respond_to :alternate_titles }
  it { should respond_to :alternate_authors }
  it { should respond_to :popular_count }
  it { should respond_to :permission_giver }
  it { should respond_to :published }
  it { should respond_to :published_at }
  it { should respond_to :alternate_editors }
  it { should respond_to :alternate_translators }
  it { should respond_to :alternate_years }
  it { should respond_to :summary }
  it { should respond_to :citation }

  it { should have_and_belong_to_many :themes }
  it { should have_and_belong_to_many :topics }
  it { should have_and_belong_to_many :tags }
  it { should have_and_belong_to_many :eras }
  it { should have_and_belong_to_many :regions }
  it { should have_and_belong_to_many :referenced_documents }
  it { should have_and_belong_to_many :referencing_documents }
  it { should have_many(:pages).dependent :destroy }
  it { should have_one :body }
  it { should belong_to :document_type }
  it { should belong_to :reference_type }
  it { should belong_to :language }
  it { should have_and_belong_to_many :contributors }

  it { should accept_nested_attributes_for :pages }
  it { should accept_nested_attributes_for :body }

  it 'adds http:// to source urls that do not have it' do
    document = create :document, source_url: 'www.example.org'
    document.reload
    expect(document.source_url).to eq 'http://www.example.org'
  end

  describe '#log_review' do

    let(:user) { create(:user) }

    context 'a not-reviewed document gets flagged as reviewed' do
      it 'creates a DocumentReview object' do
        user = create(:user)
        document = create(:document)

        document.reviewing_user = user
        expect {
          document.update! reviewed: true
        }.to change { document.reload.document_reviews.count }.by(1)
        expect(document.document_reviews.last.user).to eq user
      end
    end

    context 'a reviewed document gets flagged as not-reviewed' do
      it 'does not create a DocumentReview object' do
        document = create(:document, reviewed: true, reviewing_user: user)

        expect {
          document.update! reviewed: false
        }.to change { document.reload.document_reviews.count }.by(0)
      end
    end

    context 'a not-reviewed document stays not-reviewed' do
      it 'does not create a DocumentReview object' do
        document = create(:document)

        expect {
          document.update! reviewed: false
        }.to change { document.reload.document_reviews.count }.by(0)
      end
    end

    context 'a reviewed document stays reviewed' do
      it 'does not create a DocumentReview object'  do
        document = create(:document, reviewed: true, reviewing_user: user)

        expect {
          document.update! reviewed: true
        }.to change { document.reload.document_reviews.count }.by(0)
      end
    end

  end

  describe '#viewable_by?' do
    let(:contributor) { create(:user) }
    let(:readers) do
      {
        'a signed-out visitor' => nil,
        'a user who is not an Editor' => create(:user),
        'a contributor' => contributor,
        'an Editor' => create(:user, is_editor: true)
      }
    end

    [
      ['a signed-out visitor', true, true],
      ['a signed-out visitor', false, false],
      ['a user who is not an Editor', true, true],
      ['a user who is not an Editor', false, false],
      ['a contributor', true, true],
      ['a contributor', false, true],
      ['an Editor', true, true],
      ['an Editor', false, true]
    ].each do |who, published, readable|
      it "#{who} #{readable ? 'can' : 'cannot'} read #{published ? 'a published' : 'an unpublished'} document" do
        # The owner is none of the readers, so only each reader's own rule
        # can let them in.
        document = create(:document, contributors: [contributor], user: create(:user), published: published)
        expect(document.viewable_by?(readers[who])).to be readable
      end
    end
  end

  describe '#authenticate_content_password' do
    it 'accepts the password' do
      expect(Document.new(content_password: 'invented').authenticate_content_password('invented')).to be true
    end

    it 'refuses another password' do
      expect(Document.new(content_password: 'invented').authenticate_content_password('wrong')).to be false
    end

    # A document with no password holds nil, or '' once the admin form has
    # saved it.
    [nil, ''].product([nil, '']).each do |stored, sent|
      it "refuses #{sent.inspect} when the stored password is #{stored.inspect}" do
        expect(Document.new(content_password: stored).authenticate_content_password(sent)).to be false
      end
    end
  end

  describe '#txt_to_html' do
    it 'renders page text as HTML paragraphs' do
      expect(Document.new.txt_to_html('Some text')).to eq "<p>Some text</p>\n"
    end

    it 'marks Arabic paragraphs right to left' do
      expect(Document.new.txt_to_html('نص عربي')).to include('<p class="rtl">')
    end

    # Page text comes from uploaded PDFs, so it must not be able to choose a
    # template file for the converter to read.
    it 'ignores a template option set inside the text' do
      text = %({::options template="#{Rails.root.join('Gemfile')}" /}\nSome text)
      expect(Document.new.txt_to_html(text)).not_to include('rubygems.org')
    end
  end

  # The pdf:regenerate rake tasks call this. See #92.
  describe '.regenerate_all' do
    let(:pdf) { Rails.root.join('spec', 'fixtures', 'files', 'three-pages.pdf') }

    # Saving a document with a PDF queues a rebuild without text. The spy
    # is in place before the documents are made, so those jobs do not
    # reach Redis, and the examples count only the rebuilds with text.
    before { allow(RegeneratePdfWorker).to receive(:perform_async) }

    let!(:scan) { create(:document, document_style: 'scan', pdf: File.open(pdf)) }
    let!(:scannotext) { create(:document, document_style: 'scannotext', pdf: File.open(pdf)) }

    before do
      create(:document, document_style: 'noscan', pdf: File.open(pdf))
      create(:document, document_style: 'scan')
    end

    after { FileUtils.rm_rf(CarrierWave::Uploader::Base.root) }

    it 'queues a rebuild for each scan that has a PDF' do
      Document.regenerate_all(with_text: true)
      expect(RegeneratePdfWorker).to have_received(:perform_async).with(anything, true).twice
      expect(RegeneratePdfWorker).to have_received(:perform_async).with(scan.id, true)
      expect(RegeneratePdfWorker).to have_received(:perform_async).with(scannotext.id, true)
    end

    it 'queues a rebuild for one document when given its id' do
      Document.regenerate_all(with_text: true, id: scan.id.to_s)
      expect(RegeneratePdfWorker).to have_received(:perform_async).with(anything, true).once
      expect(RegeneratePdfWorker).to have_received(:perform_async).with(scan.id, true)
    end
  end

  describe 'PDF page images' do
    let(:document) { Document.new(id: 999_999) }

    after { FileUtils.rm_rf(File.join(Document::BASE_PAGE_DIRECTORY, '999999')) }

    it 'reads a range of PDF pages at 300 dpi' do
      allow(document).to receive_message_chain(:pdf, :current_path).and_return('/tmp/scan.pdf')
      info = Magick::Image::Info.new
      expect(Magick::Image).to receive(:read).with('/tmp/scan.pdf[0-4]') { |*, &block| block.call(info) }

      document.extract_page_range(start_index: 0, end_index: 4)

      expect([info.format, info.density]).to eq %w[PDF 300]
    end

    it 'writes each page as a JPEG without an alpha channel' do
      page = Magick::Image.new(20, 20)
      page.format = 'PNG'
      page.alpha(Magick::ActivateAlphaChannel)
      allow(document).to receive(:extract_page_range).and_return([page])

      path = document.extract_pdf_images_to_disk(page_count: 1).first
      written = Magick::Image.read(path).first

      expect([written.format, written.alpha?]).to eq ['JPEG', false]
    end
  end

end
