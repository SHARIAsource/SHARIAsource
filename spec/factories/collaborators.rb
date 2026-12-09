FactoryBot.define do
  factory :collaborator do
    sequence(:name) {|n| "Test-Collaborator-#{n}" }
  end
end
