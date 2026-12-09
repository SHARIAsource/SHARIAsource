FactoryBot.define do
  factory :user do
    sequence(:email) {|n| "user-#{n}@example.org" }
    password { 'testpassword' }
    password_confirmation { 'testpassword' }
    first_name { 'John' }
    last_name { 'Al Doe' }
    # Both are required: config.load_defaults 5.0 makes belongs_to required.
    collaborator
    role
  end
end
