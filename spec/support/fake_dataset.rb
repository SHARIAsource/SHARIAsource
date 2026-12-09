# Loads the invented dataset in db/seeds/development.rb once for a group of
# examples, inside a transaction that is rolled back after the group. Each
# example still rolls back its own changes, so all of them see the same data.
RSpec.shared_context 'fake dataset' do
  before(:context) do
    ActiveRecord::Base.connection.begin_transaction(joinable: false)
    Sprig.configure { |config| config.logger = Logger.new(File::NULL) }
    load Rails.root.join('db', 'seeds', 'development.rb')
    # The seeded Editor has the Editor role but not the flag the admin checks.
    User.find_by!(email: 'editor@example.org').update!(is_editor: true, accepted_terms: true)
  end

  after(:context) do
    ActiveRecord::Base.connection.rollback_transaction
  end
end
