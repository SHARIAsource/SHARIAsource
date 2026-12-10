require 'rails_helper'

describe User do
  it { should respond_to :is_editor? }
  it { should respond_to :requires_approval? }
  it { should respond_to :about }
  it { should respond_to :avatar }
  it { should respond_to :disabled? }
  it { should validate_presence_of :first_name }
  it { should validate_presence_of :last_name }
  it { should belong_to :collaborator }
  it { should have_and_belong_to_many :documents }

  it 'is a closure tree' do
    expect(User).to be_a_closure_tree
  end

  describe 'last_name_without_articles' do
    before :each do
      ['Al Doe', 'Al-Doe', 'El Doe', 'El-Doe'].each do |last_name|
        create :user, last_name: last_name
      end
    end

    it 'removes articles' do
      expect(User.all.pluck(:last_name_without_articles)).to eq ['Doe']*4
    end
  end

  describe '#can_edit? for a document' do
    # The supervisor is two levels above the contributor.
    let(:supervisor) { create(:user) }
    let(:contributor) { create(:user, parent: create(:user, parent: supervisor)) }
    let(:document) { create(:document, contributors: [contributor]) }

    it 'lets an Editor edit it' do
      expect(create(:user, is_editor: true).can_edit?(document)).to be true
    end

    it 'lets a contributor edit it' do
      expect(contributor.can_edit?(document)).to be true
    end

    it 'lets a supervisor of a contributor edit it' do
      expect(supervisor.can_edit?(document)).to be true
    end

    # With three contributors, a check that read only one of them would
    # refuse at least two, whichever one it read.
    it 'lets each contributor of a document with several edit it, and a supervisor of any of them' do
      boss = create(:user)
      contributors = [create(:user), create(:user, parent: boss), create(:user)]
      shared = create(:document, contributors: contributors)
      contributors.each do |user|
        expect(user.can_edit?(shared)).to be(true), "contributor #{contributors.index(user) + 1} cannot edit"
      end
      expect(boss.can_edit?(shared)).to be true
    end

    it 'keeps a user under a contributor from editing it' do
      expect(create(:user, parent: contributor).can_edit?(document)).to be false
    end

    it 'keeps an unrelated user from editing it' do
      expect(create(:user).can_edit?(document)).to be false
    end
  end

  # The disabled column has no default, so an account may have no value.
  # It signs in, so it counts as enabled. See #102.
  describe '.enabled' do
    it 'has an account with no value for disabled and leaves out a disabled one' do
      blank = create(:user, disabled: nil)
      enabled = create(:user, disabled: false)
      disabled = create(:user, disabled: true)
      expect(User.enabled).to include(blank, enabled)
      expect(User.enabled).not_to include(disabled)
    end
  end

  describe 'name' do
    it 'combines first and last name' do
      user = build :user, first_name: 'John', last_name: 'Doe'
      expect(user.name).to eq 'John Doe'
    end
  end
end
