require 'rails_helper'

RSpec.describe 'Unknown paths', type: :request do
  it 'answers 404 for an unknown page' do
    get '/this-page-does-not-exist'
    expect(response).to have_http_status(:not_found)
  end

  it 'answers 404 with no body for an unknown file' do
    get '/uploads/nope/missing.png'
    expect(response).to have_http_status(:not_found)
    expect(response.body).to be_empty
  end
end
