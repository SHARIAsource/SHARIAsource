require 'rails_helper'
require 'rails/secrets'

# The production image copies config/secrets.example.yml to
# config/secrets.yml, and Devise reads it when the app starts.
RSpec.describe 'config/secrets.example.yml' do
  def secret_key_base_for(value)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('SECRET_KEY_BASE').and_return(value)
    path = Rails.root.join('config', 'secrets.example.yml').to_s
    Rails::Secrets.parse([path], env: 'production')[:secret_key_base]
  end

  # Unquoted, each of these failed to parse or came back as another value.
  ['!abc', '%abc', 'a: b #c', '{x}', '"q"', '@at', '`tick', '&anchor', '*alias', '- dash'].each do |value|
    it "reads a SECRET_KEY_BASE of #{value} as it is" do
      expect(secret_key_base_for(value)).to eq value
    end
  end

  it 'reads a plain SECRET_KEY_BASE, and nil when there is none' do
    expect(secret_key_base_for('plainvalue123')).to eq 'plainvalue123'
    expect(secret_key_base_for(nil)).to be_nil
  end
end
