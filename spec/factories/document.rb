FactoryBot.define do
  factory :document do
    contributors { [FactoryBot.create(:user)] }
    user { contributors.first }
    document_type
    language
    reference_type
    title { 'Test Document' }
  end
end
