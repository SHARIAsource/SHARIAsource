require 'rails_helper'

# Signing in and out, signing up and resetting a password, each sent as
# the form on its page sends it.
RSpec.describe 'Accounts', type: :request do
  include_context 'fake dataset'

  let(:editor) { User.find_by!(email: 'editor@example.org') }

  # The admin opens for a signed-in Editor and sends anyone else to the
  # login page.
  def expect_signed_in(signed_in)
    get '/admin/documents/published'
    if signed_in
      expect(response).to have_http_status(:ok)
    else
      expect(response).to redirect_to('/users/login')
    end
  end

  def sign_in_with(password)
    post '/users/login', params: { user: { email: 'editor@example.org', password: password, remember_me: '0' } }
  end

  it 'signs an Editor in, back to the page they asked for, and out again' do
    expect_signed_in false
    expect { sign_in_with 'testpassword' }.to change { editor.reload.sign_in_count }.by(1)
    expect(response).to redirect_to('/admin/documents/published')
    expect_signed_in true

    delete '/users/logout'
    expect(response).to redirect_to('/')
    expect_signed_in false
  end

  it 'refuses a wrong password' do
    sign_in_with 'wrongpassword'
    expect(response.body).to match(/Invalid email or password/i)
    expect_signed_in false
  end

  it 'signs up a new account' do
    pending('a new User needs a collaborator and a role, which the sign-up form does not ask for')
    post '/users', params: {
      user: { email: 'new-reader@example.org', first_name: 'Example', last_name: 'Reader',
              password: 'newpassword', password_confirmation: 'newpassword' }
    }
    expect(response).to redirect_to('/')
    expect(User.find_by!(email: 'new-reader@example.org')).to have_attributes(first_name: 'Example', last_name: 'Reader')
  end

  it 'resets a password from the link in the mail' do
    post '/users/password', params: { user: { email: 'editor@example.org' } }
    expect(response).to redirect_to('/users/login')

    mail = ActionMailer::Base.deliveries.last
    expect(mail.to).to eq ['editor@example.org']
    link = mail.body.to_s[/href="([^"]+)"/, 1]
    expect(link).to start_with('http://www.example.com/users/password/edit?reset_password_token=')

    get link
    expect(response).to have_http_status(:ok)
    token = Nokogiri::HTML(response.body).at_css('input[name="user[reset_password_token]"]')['value']
    put '/users/password', params: {
      user: { reset_password_token: token, password: 'newpassword', password_confirmation: 'newpassword' }
    }
    # Devise signs the user in once the password is set.
    expect(response).to redirect_to('/')
    expect_signed_in true
    expect(editor.reload.valid_password?('newpassword')).to be true
    expect(editor.valid_password?('testpassword')).to be false
  end
end
