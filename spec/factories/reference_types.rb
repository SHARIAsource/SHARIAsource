FactoryBot.define do
  factory :reference_type do
    sequence(:name) {|n| "Test-Reference-Type-#{n}" }
  end
end
