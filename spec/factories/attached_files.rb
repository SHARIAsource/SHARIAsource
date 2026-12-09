FactoryBot.define do
  factory :attached_file do
    user { nil }
    token { 'MyString' }
    file { 'MyString' }
    attachable { nil }
  end
end
