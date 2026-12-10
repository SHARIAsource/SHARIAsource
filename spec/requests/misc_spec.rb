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

  # The test environment turns forgery protection off, and with it the
  # check that refuses a JavaScript answer to a cross-origin GET. See #127.
  context 'with forgery protection on, as in production' do
    around do |example|
      allowed = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = allowed
    end

    %w[/nope /nope.js /some/dir/nope.js /nope.json /nope.xml /nope.rss /nope.pdf /nope.css /nope.nosuchformat].each do |path|
      it "answers 404 for #{path}" do
        get path
        expect(response).to have_http_status(:not_found)
      end
    end

    it 'answers 404 to a request that asks for JavaScript' do
      get '/nope', headers: { 'Accept' => 'text/javascript' }
      expect(response).to have_http_status(:not_found)
    end
  end
end
