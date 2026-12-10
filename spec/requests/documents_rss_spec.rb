require 'rails_helper'

describe 'GET /documents.rss', type: :request do
  # The test run has no Solr, so keep Document saves from indexing.
  around do |example|
    solr = Sunspot.session
    Sunspot.session = Sunspot::Rails::StubSessionProxy.new(solr)
    example.run
    Sunspot.session = solr
  end

  let(:document) do
    user = create(:user, collaborator: Collaborator.create!(name: 'Collaborator'), role: create(:role))
    create(:document, contributors: [user], user: user,
                      reference_type: ReferenceType.create!(name: 'Reference'),
                      document_style: 'scan', published: true)
  end

  it 'skips a scanned page that has no image' do
    # Set the stored file name directly, so no real image is needed.
    document.pages.create!(number: 1).update_column(:image, 'scan.png')
    document.pages.create!(number: 2)

    get '/documents.rss'

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('thumb_scan.png')
  end

  it 'says so when no page of a scan has an image' do
    document.pages.create!(number: 1)

    get '/documents.rss'

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('No content provided.')
  end

  it 'dates an item by the time its record was made, in the RFC 822 form' do
    document.update_column(:created_at, Time.utc(2019, 3, 20, 12))

    get '/documents.rss'

    expect(response.body).to include('<pubDate>Wed, 20 Mar 2019 12:00:00 +0000</pubDate>')
  end
end
