require 'rails_helper'

# Signing in and out, editing one's own account and resetting a password,
# each sent as the form on its page sends it.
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

  # Staff make accounts in the admin, so there is no sign-up. See #124.
  describe 'sign-up' do
    # Rails answers 404 for a path with no route; the specs raise it
    # instead. /users/signup falls through to the Misc. pages, which
    # answer 404 themselves.
    it 'has no page and refuses the form the page used to send' do
      get '/users/signup'
      expect(response).to have_http_status(:not_found)
      expect {
        post '/users', params: {
          user: { email: 'new-reader@example.org', first_name: 'Example', last_name: 'Reader',
                  password: 'newpassword', password_confirmation: 'newpassword' }
        }
      }.to raise_error(ActionController::RoutingError)
      expect(User.find_by(email: 'new-reader@example.org')).to be_nil
    end

    it 'has no link on the login page' do
      get '/users/login'
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to match(%r{/users/signup|sign ?up}i)
    end
  end

  it 'lets a signed-in user change their own password but not delete their account' do
    sign_in editor
    put '/users', params: {
      user: { email: 'editor@example.org', password: 'newpassword', password_confirmation: 'newpassword',
              current_password: 'testpassword', accepted_terms: '1' }
    }
    expect(response).to redirect_to('/')
    expect(editor.reload.valid_password?('newpassword')).to be true
    expect_signed_in true

    expect { delete '/users' }.to raise_error(ActionController::RoutingError)
    expect(User.exists?(editor.id)).to be true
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
