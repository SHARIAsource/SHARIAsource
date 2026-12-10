require 'rails_helper'

# The edit-account page after a save that fails. Devise's error block
# sits at the top of the form and lists each reason.
RSpec.describe 'Account errors', type: :request do
  let(:user) { create(:user) }

  before { sign_in user }

  it 'lists the reasons at the top of the form and saves nothing' do
    put '/users', params: {
      user: { email: user.email, password: 'newpassword', password_confirmation: 'otherpassword',
              current_password: 'wrongpassword', accepted_terms: '1' }
    }

    block = Nokogiri::HTML(response.body).at_css('form#edit_user > #error_explanation')
    expect(block.at_css('h2').text.strip).to eq '2 errors prohibited this user from being saved:'
    expect(block.css('li').map(&:text)).to eq [
      "Password confirmation doesn't match Password",
      'Current password is invalid'
    ]
    expect(user.reload.valid_password?('testpassword')).to be true
  end

  it 'shows no error block before the form is sent' do
    get '/users/edit'
    expect(response).to have_http_status(:ok)
    expect(response.body).to include 'id="edit_user"'
    expect(response.body).not_to include 'error_explanation'
  end
end
