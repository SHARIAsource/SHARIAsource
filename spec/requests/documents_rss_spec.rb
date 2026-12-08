require 'rails_helper'

describe 'GET /documents.rss', type: :request do
  # The test run has no Solr, so keep Document saves from indexing.
  around do |example|
    solr = Sunspot.session
    Sunspot.session = Sunspot::Rails::StubSessionProxy.new(solr)
    example.run
    Sunspot.session = solr
  end

  it 'skips a scanned page that has no image' do
    user = create(:user, collaborator: Collaborator.create!(name: 'Collaborator'), role: create(:role))
    document = create(:document, contributors: [user], user: user,
                                 reference_type: ReferenceType.create!(name: 'Reference'),
                                 document_style: 'scan', published: true)
    # Set the stored file name directly, so no real image is needed.
    document.pages.create!(number: 1).update_column(:image, 'scan.png')
    document.pages.create!(number: 2)

    get '/documents.rss'

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('thumb_scan.png')
  end
end
