require 'rails_helper'

# Creates, updates and deletes through the admin's forms, as an Editor.
# Each example sends the fields its form sends, under the names the form
# gives them, and then reads the record back. Uploads are in
# admin_uploads_spec.rb and the list order in admin_order_spec.rb.
RSpec.describe 'Admin writes', type: :request do
  include_context 'fake dataset'

  let(:editor) { User.find_by!(email: 'editor@example.org') }

  before { sign_in editor }

  # Each field comes back from the record as its column casts the form's
  # string.
  def expect_saved(record, fields)
    record.reload
    fields.each do |name, value|
      saved = record.public_send(name)
      sent = record.class.type_for_attribute(name.to_s).cast(value)
      expect(saved).to eq(sent), "#{name} is #{saved.inspect}, not #{sent.inspect}"
    end
  end

  # The lists with one plain form each: a name and the fields below.
  # Procs run inside the example, where the seeded records exist.
  {
    'topics' => [Topic, -> { {} }],
    'themes' => [Theme, -> { { archived: '1' } }],
    'eras' => [Era, lambda {
      { parent_id: Era.find_by!(name: 'Umayyads').id.to_s, start_year_gregorian: '661', end_year_gregorian: '750',
        start_year_hijri: '41', end_year_hijri: '132', gregorian_display: '661-750', hijri_display: '41-132',
        extended: '1' }
    }],
    'regions' => [Region, -> { { latitude: '33.5', longitude: '66.25', parent_id: Region.find_by!(name: 'Asia').id.to_s } }],
    'document-types' => [DocumentType, lambda {
      { parent_id: DocumentType.find_by!(name: 'Expert Analysis').id.to_s, sort_order: '7' }
    }],
    'reference-types' => [ReferenceType, -> { {} }],
    'languages' => [Language, -> { {} }],
    'tags' => [Tag, -> { {} }],
    'collaborators' => [Collaborator, lambda {
      { url: 'https://example.org/library', featured_library_position: '2', description: '<p>An invented library.</p>' }
    }]
  }.each do |path, (model, fields)|
    describe "/admin/#{path}" do
      let(:key) { model.model_name.param_key }

      it 'creates a record' do
        sent = fields.call.merge(name: 'Example New Entry')
        post "/admin/#{path}", params: { key => sent }
        expect(response).to redirect_to("/admin/#{path}")
        expect_saved model.find_by!(name: 'Example New Entry'), sent
      end

      it 'updates a record' do
        record = model.create!(name: 'Example Old Entry', sort_order: 1)
        sent = fields.call.merge(name: 'Example Renamed Entry')
        patch "/admin/#{path}/#{record.id}", params: { key => sent }
        expect(response).to redirect_to("/admin/#{path}")
        expect_saved record, sent
      end

      it 'deletes a record' do
        record = model.create!(name: 'Example Entry To Delete', sort_order: 1)
        delete "/admin/#{path}/#{record.id}"
        expect(response).to redirect_to("/admin/#{path}")
        expect(model.exists?(record.id)).to be false
      end
    end
  end

  describe '/admin/miscs' do
    let(:fields) { { title: 'Example Page', slug: 'example-page', body: '<p>Invented text.</p>' } }

    it 'creates a page' do
      post '/admin/miscs', params: { misc: fields }
      expect(response).to redirect_to('/admin/miscs')
      expect(Misc.find_by!(slug: 'example-page')).to have_attributes(fields)
    end

    it 'refuses a slug that the CDN sends elsewhere' do
      post '/admin/miscs', params: { misc: fields.merge(slug: 'media-kit') }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('cannot start with')
      expect(Misc.exists?(slug: 'media-kit')).to be false
    end

    # An error shows with the form it belongs to, and not again on the next
    # page. See #158.
    it 'shows the error of a save that fails on its form only' do
      post '/admin/miscs', params: { misc: fields.merge(slug: 'media-kit') }
      expect(response.body).to include('cannot start with')
      get '/admin/miscs'
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('cannot start with')
    end

    # A message set before a redirect shows on the page it leads to.
    it 'shows the error of a delete that fails on the list it returns to' do
      page = Misc.find_by!(slug: 'credits')
      allow(Misc).to receive(:find).with(page.id.to_s).and_return(page)
      allow(page).to receive(:destroy).and_return(false)
      delete "/admin/miscs/#{page.id}"
      expect(response).to redirect_to('/admin/miscs')
      follow_redirect!
      expect(response.body).to include('An error occurred while trying to delete that misc page')
    end

    it 'updates a page' do
      page = Misc.find_by!(slug: 'about')
      patch "/admin/miscs/#{page.id}", params: { misc: fields }
      expect(response).to redirect_to('/admin/miscs')
      expect(page.reload).to have_attributes(fields)
    end

    it 'deletes a page' do
      page = Misc.find_by!(slug: 'credits')
      delete "/admin/miscs/#{page.id}"
      expect(response).to redirect_to('/admin/miscs')
      expect(Misc.exists?(page.id)).to be false
    end
  end

  describe '/admin/named_filters' do
    let!(:parent) { NamedFilter.create!(name: 'Example Parent Filter', q: 'Example') }
    let(:document) { Document.find_by!(title: 'Example Historical Primary Sources') }
    let(:fields) do
      {
        name: 'Example Filter', parent_id: parent.id.to_s, q: 'Example', quick_create_url: '',
        user_id: editor.id.to_s,
        date_from: '1900-01-01', date_to: '2020-12-31', date_format: 'ce',
        language_id: Language.find_by!(name: 'Arabic').id.to_s, invert_language_id: '1',
        topic_id: Topic.first.id.to_s, invert_topic_id: '0',
        theme_id: '', invert_theme_id: '0', region_id: '', invert_region_id: '0',
        era_id: '', invert_era_id: '0', document_type_id: '', invert_document_type_id: '0',
        project_id: Project.find_by!(name: 'Example Project 1').id.to_s, priority: '2',
        named_filter_document_ids: ['', document.id.to_s],
        named_filter_additional_document_ids: [''], named_filter_excluded_document_ids: ['']
      }
    end

    def expect_filter(filter)
      expect(filter).to have_attributes(
        parent: parent, q: 'Example', user: editor, date_from: Date.new(1900, 1, 1),
        date_to: Date.new(2020, 12, 31), date_format: 'ce', language: Language.find_by!(name: 'Arabic'),
        invert_language_id: true, topic: Topic.first, invert_topic_id: false, theme: nil,
        project: Project.find_by!(name: 'Example Project 1'), priority: 2
      )
      expect(filter.named_filter_documents).to eq [document]
    end

    it 'creates a filter under a parent' do
      post '/admin/named_filters', params: { named_filter: fields }
      expect(response).to redirect_to('/admin/named_filters')
      expect_filter NamedFilter.find_by!(name: 'Example Filter')
    end

    it 'creates a top-level filter' do
      post '/admin/named_filters', params: { named_filter: fields.merge(parent_id: '') }
      expect(response).to redirect_to('/admin/named_filters')
      expect(NamedFilter.find_by!(name: 'Example Filter').parent).to be_nil
    end

    it 'updates a filter' do
      filter = NamedFilter.create!(name: 'Example Old Filter', parent: parent)
      patch "/admin/named_filters/#{filter.id}", params: { named_filter: fields }
      expect(response).to redirect_to('/admin/named_filters')
      expect(filter.reload.name).to eq 'Example Filter'
      expect_filter filter
    end

    # See #148. The date inputs take any year, and the format is a choice.
    it 'saves a range in an early year and shows it again on the edit form' do
      post '/admin/named_filters', params: { named_filter: fields.merge(date_from: '0750-03-01', date_to: '') }
      filter = NamedFilter.find_by!(name: 'Example Filter')
      expect(filter).to have_attributes(date_from: Date.new(750, 3, 1), date_to: nil, date_format: 'ce')

      get "/admin/named_filters/#{filter.id}/edit"
      form = Nokogiri::HTML(response.body)
      dates = %w[date_from date_to].map do |name|
        form.css(%(input[type=date][name="named_filter[#{name}]"])).map { |input| input['value'].to_s }
      end
      expect(dates).to eq [['0750-03-01'], ['']]
      format = form.css('select[name="named_filter[date_format]"] option')
      expect(format.map { |option| option['value'].to_s }).to eq ['', 'ce', 'ah']
      expect(format.select { |option| option['selected'] }.map { |option| option['value'] }).to eq ['ce']
    end

    # A date column holds only the days of its own calendar. It has no 30th
    # of the second month, which an AH range can end on, and no 29 February
    # 1300, which Ruby takes for a date and Postgres does not. See #177.
    {
      date_to: ['1440-02-30', 'Date to is not a day a named filter can store. ' \
                              'End the range a day earlier, or on the first day of the next month.'],
      date_from: ['1300-02-29', 'Date from is not a day a named filter can store. ' \
                                'Start the range a day earlier, or on the first day of the next month.']
    }.each do |field, (date, message)|
      it "refuses #{date} as #{field} on the new filter form, and says what to do" do
        post '/admin/named_filters', params: { named_filter: fields.merge(date_format: 'ah', field => date) }
        expect(NamedFilter.exists?(name: 'Example Filter')).to be false
        expect(response).to have_http_status(:ok)
        form = Nokogiri::HTML(response.body)
        expect(form.css('.alert-box.alert').map { |box| box.text.delete('×').strip }).to eq [message]
        # The other bound stays as it was typed.
        other = field == :date_to ? :date_from : :date_to
        expect(form.at_css(%(input[name="named_filter[#{other}]"]))['value']).to eq fields[other]
      end

      it "refuses #{date} as #{field} on the edit form, and keeps the date the filter had" do
        filter = NamedFilter.create!(name: 'Example Old Filter', date_from: '1369-09-01', date_to: '1440-02-29', date_format: 'ah')
        patch "/admin/named_filters/#{filter.id}", params: { named_filter: { name: 'Example Old Filter', field => date } }
        expect(filter.reload).to have_attributes(date_from: Date.new(1369, 9, 1), date_to: Date.new(1440, 2, 29))
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(message)
      end
    end

    # The quick-create box takes the address of a search, and reads it as
    # the search page does.
    def quick_create(name, query)
      post '/admin/named_filters',
           params: { named_filter: { name: name, quick_create_url: "http://www.example.com/search?#{query}" } }
      expect(response).to redirect_to('/admin/named_filters')
      NamedFilter.find_by!(name: name)
    end

    it 'quick-creates a filter from a search with a CE range' do
      filter = quick_create('Example CE Filter',
                            'q=waqf&date_format=ce&date_from=06%2F15%2F1950&date_to=12%2F31%2F1999')
      expect(filter).to have_attributes(q: 'waqf', date_format: 'ce',
                                        date_from: Date.new(1950, 6, 15), date_to: Date.new(1999, 12, 31))

      # A bound that is not a date is left out, as on the search page.
      filter = quick_create('Example Half Filter', 'q=&date_format=ce&date_from=13%2F01%2F1950&date_to=12%2F31%2F1999')
      expect(filter).to have_attributes(date_from: nil, date_to: Date.new(1999, 12, 31))
    end

    it 'quick-creates a filter from a search with an AH range and a contributor' do
      contributor = User.find_by!(email: 'contributor@example.org')
      # The search takes 1440/02/30 as a To date to end the second month.
      filter = quick_create('Example AH Filter', 'q=&date_format=ah&date_from=1369%2F09%2F01' \
                                                 "&date_to=1440%2F02%2F30&contributor%5B%5D=#{contributor.id}")
      expect(filter).to have_attributes(date_format: 'ah', date_from: Date.new(1369, 9, 1),
                                        date_to: Date.new(1440, 2, 29), user: contributor)
    end

    # A date column cannot hold an AH date whose numbers have no CE day,
    # such as 1582/10/10 (see #177). It is left out, like a bound that is
    # not a date.
    it 'quick-creates a filter from a search whose AH date has no CE day of its numbers' do
      filter = quick_create('Example Reform Filter', 'q=&date_format=ah&date_from=1582%2F10%2F10&date_to=1582%2F12%2F01')
      expect(filter).to have_attributes(date_format: 'ah', date_from: nil, date_to: Date.new(1582, 12, 1))
    end

    # See #178: the select listed only Editors, so it showed this filter's
    # contributor as blank, and a save cleared it.
    it 'keeps a contributor who is not an Editor when the edit form is saved' do
      contributor = User.find_by!(email: 'contributor@example.org')
      expect(contributor.is_editor).to be false
      filter = NamedFilter.create!(name: 'Example Contributor Filter', user: contributor)

      get "/admin/named_filters/#{filter.id}/edit"
      select = Nokogiri::HTML(response.body).at_css('select[name="named_filter[user_id]"]')
      shown = select.css('option[selected]').map { |option| option['value'] }
      expect(shown).to eq [contributor.id.to_s]
      expect(select.css('option').map { |option| option['value'] }).to include(editor.id.to_s)

      # The form sends what the select shows.
      patch "/admin/named_filters/#{filter.id}", params: { named_filter: { name: filter.name, user_id: shown.first.to_s } }
      expect(response).to redirect_to('/admin/named_filters')
      expect(filter.reload.user).to eq contributor
    end

    it 'deletes a filter' do
      filter = NamedFilter.create!(name: 'Example Filter To Delete', parent: parent)
      delete "/admin/named_filters/#{filter.id}"
      expect(response).to redirect_to('/admin/named_filters')
      expect(NamedFilter.exists?(filter.id)).to be false
    end
  end

  describe '/admin/projects' do
    let(:fields) do
      {
        name: 'Example Project 4', slug: 'example-project-four', description: '<p>An invented project.</p>',
        attribution: '<p>Invented by the specs.</p>', published: '1', user_ids: ['', editor.id.to_s],
        scale_photo: '1', photo_cache: ''
      }
    end

    def expect_project(project)
      expect(project).to have_attributes(
        name: 'Example Project 4', slug: 'example-project-four', description: '<p>An invented project.</p>',
        attribution: '<p>Invented by the specs.</p>', published: true, scale_photo: true
      )
      expect(project.users).to eq [editor]
    end

    it 'creates a project' do
      post '/admin/projects', params: { project: fields }
      expect(response).to redirect_to('/admin/projects/example-project-four/edit')
      expect_project Project.find_by!(slug: 'example-project-four')
    end

    it 'makes the slug from the name when the slug box is empty' do
      post '/admin/projects', params: { project: fields.merge(slug: '') }
      # A second one would collide with an empty slug.
      post '/admin/projects', params: { project: fields.merge(name: 'Example Project 5', slug: '') }
      expect(Project.find_by!(name: 'Example Project 4').slug).to eq 'example-project-4'
      expect(Project.find_by!(name: 'Example Project 5').slug).to eq 'example-project-5'
    end

    it 'makes the slug from the name when the slug box is cleared' do
      project = Project.find_by!(name: 'Example Project 1')
      patch "/admin/projects/#{project.slug}", params: { project: fields.merge(slug: '') }
      expect(project.reload.slug).to eq 'example-project-4'
    end

    it 'adds a suffix to a slug made from the name when another project has that slug' do
      project = Project.find_by!(name: 'Example Project 1')
      patch "/admin/projects/#{project.slug}", params: { project: fields.merge(name: 'Example Project 2', slug: '') }
      expect(project.reload.slug).to start_with('example-project-2-')
      expect(URI(response.location).path).to eq "/admin/projects/#{project.slug}/edit"
    end

    it "shows the form again when the slug box has another project's slug" do
      project = Project.find_by!(name: 'Example Project 1')
      patch "/admin/projects/#{project.slug}", params: { project: fields.merge(slug: 'example-project-2') }
      expect(response).to have_http_status(:ok)
      form = Nokogiri::HTML(response.body)
      expect(form.text).to include('Project slug should be unique')
      expect(form.at_css('#project_name')['value']).to eq 'Example Project 4'
      expect(form.at_css('#project_slug')['value']).to eq 'example-project-2'
      # The form still saves to this project, not the one with the slug.
      expect(form.at_css("form#edit_project_#{project.id}")['action']).to eq '/admin/projects/example-project-1'
      expect(project.reload.slug).to eq 'example-project-1'
    end

    it 'updates a project and the roles of its people' do
      project = Project.find_by!(name: 'Example Project 1')
      membership = project.projects_users.first
      patch "/admin/projects/#{project.slug}", params: { project: fields.merge(
        projects_users_attributes: { '0' => {
          id: membership.id.to_s, user_id: editor.id.to_s, project_id: project.id.to_s,
          sort_order: '2', project_role: 'Project Editor', external_collaborator: '1'
        } }
      ) }
      # See #172: the notice went into the address and was not shown.
      expect(response).to redirect_to('/admin/projects/example-project-four/edit')
      expect_project project.reload
      expect(membership.reload).to have_attributes(sort_order: 2, project_role: 'Project Editor', external_collaborator: true)
      follow_redirect!
      expect(Nokogiri::HTML(response.body).css('.alert-box').map { |box| box.text.delete('×').strip })
        .to eq ['Project updated successfully']
    end

    it 'deletes a project' do
      project = Project.find_by!(name: 'Example Project 3')
      delete "/admin/projects/#{project.slug}"
      expect(response).to redirect_to('/admin/projects')
      expect(Project.exists?(project.id)).to be false
      expect(ProjectsUser.exists?(project_id: project.id)).to be false
    end
  end

  # Projects and named filters are for Editors and admins. The examples
  # above cover the seeded Editor on each action.
  describe 'projects and named filters, by role' do
    let(:project) { Project.find_by!(name: 'Example Project 1') }
    let!(:filter) { NamedFilter.create!(name: 'Example Filter', q: 'Example') }

    # A member of a project has no more rights in the admin than any other
    # user who is not an Editor or an admin.
    context 'for a member of a project who is not an Editor or an admin' do
      let(:member) { User.find_by!(email: 'contributor@example.org') }

      before do
        member.update!(accepted_terms: true)
        project.users << member
        sign_in member
      end

      it 'does not open the list of projects' do
        get '/admin/projects'
        expect(response).to redirect_to('/')
      end

      it 'does not open the new project form' do
        get '/admin/projects/new'
        expect(response).to redirect_to('/')
      end

      it "does not open their project's form" do
        get "/admin/projects/#{project.slug}/edit"
        expect(response).to redirect_to('/')
      end

      it 'does not create a project' do
        post '/admin/projects', params: { project: { name: 'Example Project 4' } }
        expect(Project.exists?(name: 'Example Project 4')).to be false
        expect(response).to redirect_to('/')
      end

      it 'does not change their project' do
        patch "/admin/projects/#{project.slug}", params: { project: { attribution: '<p>Changed.</p>' } }
        expect(project.reload.attribution).to be_nil
        expect(response).to redirect_to('/')
      end

      it 'does not delete their project' do
        delete "/admin/projects/#{project.slug}"
        expect(Project.exists?(project.id)).to be true
        expect(response).to redirect_to('/')
      end

      it 'does not open the list of named filters' do
        get '/admin/named_filters'
        expect(response).to redirect_to('/')
      end

      it 'does not open the new named filter form' do
        get '/admin/named_filters/new'
        expect(response).to redirect_to('/')
      end

      it "does not open a named filter's form" do
        get "/admin/named_filters/#{filter.id}/edit"
        expect(response).to redirect_to('/')
      end

      it 'does not create a named filter' do
        post '/admin/named_filters', params: { named_filter: { name: 'Example New Filter' } }
        expect(NamedFilter.exists?(name: 'Example New Filter')).to be false
        expect(response).to redirect_to('/')
      end

      it 'does not change a named filter' do
        patch "/admin/named_filters/#{filter.id}", params: { named_filter: { name: 'Example Renamed Filter' } }
        expect(filter.reload.name).to eq 'Example Filter'
        expect(response).to redirect_to('/')
      end

      it 'does not delete a named filter' do
        delete "/admin/named_filters/#{filter.id}"
        expect(NamedFilter.exists?(filter.id)).to be true
        expect(response).to redirect_to('/')
      end
    end

    it 'lets an admin who is not an Editor manage projects and named filters' do
      sign_in create(:user, is_admin: true, accepted_terms: true)
      ['/admin/projects', '/admin/projects/new', "/admin/projects/#{project.slug}/edit",
       '/admin/named_filters', '/admin/named_filters/new', "/admin/named_filters/#{filter.id}/edit"].each do |path|
        get path
        expect(response).to have_http_status(:ok)
      end

      post '/admin/projects', params: { project: { name: 'Example Project 4' } }
      expect(response).to redirect_to('/admin/projects/example-project-4/edit')
      patch "/admin/projects/#{project.slug}", params: { project: { attribution: '<p>Changed.</p>' } }
      expect(project.reload.attribution).to eq '<p>Changed.</p>'
      delete "/admin/projects/#{project.slug}"
      expect(Project.exists?(project.id)).to be false

      post '/admin/named_filters', params: { named_filter: { name: 'Example New Filter' } }
      expect(NamedFilter.exists?(name: 'Example New Filter')).to be true
      patch "/admin/named_filters/#{filter.id}", params: { named_filter: { name: 'Example Renamed Filter' } }
      expect(filter.reload.name).to eq 'Example Renamed Filter'
      delete "/admin/named_filters/#{filter.id}"
      expect(NamedFilter.exists?(filter.id)).to be false
    end
  end

  describe '/admin/users' do
    let(:contributor) { User.find_by!(email: 'contributor@example.org') }
    let(:author) { Author.find_by!(name: 'Example Author') }
    let(:fields) do
      {
        email: 'new-account@example.org', first_name: 'Example', last_name: 'Al Newcomer', author_id: '',
        collaborator_id: Collaborator.find_by!(name: 'Example Library 2').id.to_s, parent_id: editor.id.to_s,
        role_id: contributor.role_id.to_s, term_start_year: '2021', term_end_year: '2025',
        is_editor: '0', is_senior_scholar: '1', is_original_author: '0',
        is_password_protector: '1', requires_approval: '1', disabled: '0', avatar_cache: '',
        about: '<p>An invented account.</p>'
      }
    end

    # An Editor who is not an admin manages only the accounts under them.
    # Their form sends no Admin box.
    before { contributor.update!(parent: editor) }

    def expect_account(user, email)
      expect(user).to have_attributes(
        email: email, first_name: 'Example', last_name: 'Al Newcomer', last_name_without_articles: 'Newcomer',
        collaborator: Collaborator.find_by!(name: 'Example Library 2'), parent: editor, role: contributor.role,
        term_start_year: 2021, term_end_year: 2025, is_admin: nil, is_editor: false, is_senior_scholar: true,
        is_original_author: false, is_password_protector: true, requires_approval: true, disabled: false,
        about: '<p>An invented account.</p>'
      )
    end

    it 'creates an account and mails its owner a link to set a password' do
      post '/admin/users', params: { user: fields }
      expect(response).to redirect_to('/admin/users')
      expect_account User.find_by!(email: 'new-account@example.org'), 'new-account@example.org'
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq ['new-account@example.org']
      expect(mail.body.to_s).to include('http://www.example.com/users/password/edit?reset_password_token=')
    end

    it 'updates an account and links its author' do
      patch "/admin/users/#{contributor.id}", params: { user: fields.merge(email: 'contributor@example.org', author_id: author.id.to_s) }
      expect(response).to redirect_to('/admin/users')
      expect_account contributor.reload, 'contributor@example.org'
      expect(author.reload.user).to eq contributor
    end

    it 'returns to the list after saving an account with no author' do
      patch "/admin/users/#{contributor.id}", params: { user: fields.merge(email: 'contributor@example.org') }
      expect(response).to redirect_to('/admin/users')
      expect(flash[:notice]).to eq 'Account updated successfully'
      expect_account contributor.reload, 'contributor@example.org'
    end

    it 'shows the form again with the error when an account does not save' do
      patch "/admin/users/#{contributor.id}", params: { user: fields.merge(email: 'editor@example.org') }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Email has already been taken')
      expect(contributor.reload.email).to eq 'contributor@example.org'
    end

    # The button sends the reset flag and nothing else.
    it 'mails one password reset from the button on the list' do
      expect { patch "/admin/users/#{contributor.id}", params: { user: { force_password_reset: 'true' } } }
        .to change { ActionMailer::Base.deliveries.size }.by(1)
      expect(response).to redirect_to('/admin/users')
      expect(flash[:notice]).to eq 'Account updated successfully'
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq ['contributor@example.org']
      expect(mail.body.to_s).to include('reset_password_token=')
    end

    # The reset goes out with a save that goes through, and not otherwise.
    it 'mails no password reset with a save that is refused or fails' do
      outsider = create(:user)
      [{ is_admin: '1' }, { parent_id: outsider.id.to_s }, { email: 'editor@example.org' }].each do |sent|
        expect { patch "/admin/users/#{contributor.id}", params: { user: sent.merge(force_password_reset: 'true') } }
          .not_to(change { ActionMailer::Base.deliveries.size })
        expect(response).to have_http_status(:ok)
        expect(contributor.reload.reset_password_token).to be_nil
      end
    end

    # The button sends no author. See #144.
    it 'keeps the author linked when the button on the list resets the password' do
      author.update!(user: contributor)
      patch "/admin/users/#{contributor.id}", params: { user: { force_password_reset: 'true' } }
      expect(response).to redirect_to('/admin/users')
      expect(author.reload.user).to eq contributor
    end

    it 'unlinks the author when the form is saved with the Author box cleared' do
      author.update!(user: contributor)
      patch "/admin/users/#{contributor.id}", params: { user: fields.merge(email: 'contributor@example.org') }
      expect(response).to redirect_to('/admin/users')
      expect(author.reload.user).to be_nil
    end

    # See #192: the save cleared the link and then wrote nothing, because
    # the author it held already had the link. Every second save undid it.
    it 'keeps the author linked each time the form is saved with the author the account has' do
      author.update!(user: contributor)
      2.times do
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', author_id: author.id.to_s)
        }
        expect(response).to redirect_to('/admin/users')
        expect(author.reload.user).to eq contributor
      end
    end

    it 'creates an account linked to the author chosen on the form' do
      post '/admin/users', params: { user: fields.merge(author_id: author.id.to_s) }
      expect(response).to redirect_to('/admin/users')
      expect(author.reload.user).to eq User.find_by!(email: 'new-account@example.org')
    end

    # The value of the option selected in the Author box, if any.
    def chosen_author
      Nokogiri::HTML(response.body).at_css('#user_author_id option[selected]')&.[]('value')
    end

    # The errors the form shows.
    def error_shown
      Nokogiri::HTML(response.body).css('.alert-box.alert').map { |box| box.text.delete('×').strip }
    end

    # What a browser sends from the Supervisor box: the option marked
    # selected, or the first option when none is.
    def supervisor_sent
      options = Nokogiri::HTML(response.body).css('#user_parent_id option')
      (options.find { |option| option['selected'] } || options.first)['value']
    end

    # The form shown again after a save that fails keeps the author chosen
    # on it. See #157.
    it 'keeps the author chosen on the new account form when the save fails' do
      post '/admin/users', params: { user: fields.merge(author_id: author.id.to_s, last_name: '') }
      expect(response).to have_http_status(:ok)
      expect(chosen_author).to eq author.id.to_s
    end

    it 'keeps the author chosen on the edit form when the save fails' do
      author.update!(user: contributor)
      other = Author.create!(name: 'Example Other Author')
      get "/admin/users/#{contributor.id}/edit"
      expect(chosen_author).to eq author.id.to_s

      patch "/admin/users/#{contributor.id}", params: {
        user: fields.merge(email: 'editor@example.org', author_id: other.id.to_s)
      }
      expect(response).to have_http_status(:ok)
      expect(chosen_author).to eq other.id.to_s
    end

    it 'keeps the Author box cleared on the edit form when the save fails' do
      author.update!(user: contributor)
      patch "/admin/users/#{contributor.id}", params: { user: fields.merge(email: 'editor@example.org') }
      expect(response).to have_http_status(:ok)
      expect(chosen_author).to be_nil
    end

    # Linking an author to an account takes it from the account that had
    # it. An Editor may take it only from an account under them.
    context 'when the author chosen is linked to another account' do
      let(:outsider) { create(:user) }
      let(:refusal) do
        'That author is linked to an account you may not edit. Choose another author, or ask an admin to move it.'
      end

      before { author.update!(user: outsider) }

      it 'refuses on the edit form, says why, and saves nothing' do
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', first_name: 'Renamed', author_id: author.id.to_s)
        }
        expect(author.reload.user).to eq outsider
        expect(response).to have_http_status(:ok)
        expect(error_shown).to eq [refusal]
        expect(contributor.reload.first_name).to eq 'Example'
        # The form keeps what the Editor typed.
        expect(Nokogiri::HTML(response.body).at_css('#user_first_name')['value']).to eq 'Renamed'
      end

      it 'refuses on the new account form, says why, and makes no account' do
        post '/admin/users', params: { user: fields.merge(author_id: author.id.to_s) }
        expect(author.reload.user).to eq outsider
        expect(response).to have_http_status(:ok)
        expect(error_shown).to eq [refusal]
        expect(User.exists?(email: 'new-account@example.org')).to be false
        expect(Nokogiri::HTML(response.body).at_css('#user_email')['value']).to eq 'new-account@example.org'
      end

      it 'saves an account again with the author it already has' do
        author.update!(user: contributor)
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', author_id: author.id.to_s)
        }
        expect(response).to redirect_to('/admin/users')
        expect(author.reload.user).to eq contributor
      end

      it 'moves the author of an account under the Editor' do
        author.update!(user: create(:user, parent: editor))
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', author_id: author.id.to_s)
        }
        expect(response).to redirect_to('/admin/users')
        expect(author.reload.user).to eq contributor
      end

      it 'lets an admin move the author of any account' do
        editor.update!(is_admin: true)
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', author_id: author.id.to_s)
        }
        expect(response).to redirect_to('/admin/users')
        expect(author.reload.user).to eq contributor

        author.update!(user: outsider)
        post '/admin/users', params: { user: fields.merge(author_id: author.id.to_s) }
        expect(response).to redirect_to('/admin/users')
        expect(author.reload.user).to eq User.find_by!(email: 'new-account@example.org')
      end
    end

    # Only an admin gives or takes the admin role. Any other user places an
    # account under themselves or under an account in their own tree.
    context 'for an Editor who is not an admin' do
      let(:outsider) { create(:user) }
      let(:no_role) { 'Only an admin can change the Admin box' }
      let(:no_place) { 'The supervisor must be you or an account under you' }

      it 'does not create an account with the admin role' do
        post '/admin/users', params: { user: fields.merge(is_admin: '1') }
        expect(User.exists?(email: 'new-account@example.org')).to be false
        expect(response).to have_http_status(:ok)
        expect(error_shown).to eq [no_role]
      end

      it 'does not give the admin role to an account under them' do
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', first_name: 'Renamed', is_admin: '1')
        }
        expect(contributor.reload).to have_attributes(is_admin: nil, first_name: 'Example')
        expect(response).to have_http_status(:ok)
        expect(error_shown).to eq [no_role]
      end

      # A request that sends the box as it stands changes no role.
      it 'saves an account when the Admin box is sent as it stands' do
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', is_admin: '0')
        }
        expect(response).to redirect_to('/admin/users')
        expect(contributor.reload).to have_attributes(is_admin: false, last_name: 'Al Newcomer')
      end

      it 'does not create an account outside their tree, or with no supervisor' do
        [outsider.id.to_s, ''].each do |parent_id|
          post '/admin/users', params: { user: fields.merge(parent_id: parent_id) }
          expect(User.exists?(email: 'new-account@example.org')).to be false
          expect(response).to have_http_status(:ok)
          expect(error_shown).to eq [no_place]
        end
      end

      it 'does not move an account under them outside their tree' do
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', first_name: 'Renamed', parent_id: outsider.id.to_s)
        }
        expect(contributor.reload).to have_attributes(parent: editor, first_name: 'Example')
        expect(response).to have_http_status(:ok)
        expect(error_shown).to eq [no_place]
      end

      it 'creates an account under an account in their tree, and moves it under themselves' do
        post '/admin/users', params: { user: fields.merge(parent_id: contributor.id.to_s) }
        expect(response).to redirect_to('/admin/users')
        account = User.find_by!(email: 'new-account@example.org')
        expect(account.parent).to eq contributor

        patch "/admin/users/#{account.id}", params: { user: fields.merge(parent_id: editor.id.to_s) }
        expect(response).to redirect_to('/admin/users')
        expect(account.reload.parent).to eq editor
      end

      # See #196.
      it 'starts the new account form under themselves' do
        get '/admin/users/new'
        post '/admin/users', params: { user: fields.merge(parent_id: supervisor_sent) }
        expect(response).to redirect_to('/admin/users')
        expect(User.find_by!(email: 'new-account@example.org').parent).to eq editor
      end

      # The forms offer only what the rules allow, so the save of a form as
      # it opens is not refused.
      it 'gets forms that offer only their own tree as supervisors and lock the Admin box' do
        outsider
        get '/admin/users/new'
        form = Nokogiri::HTML(response.body)
        offered = form.css('#user_parent_id option').map { |option| option['value'] }
        expect(offered).to contain_exactly(editor.id.to_s, contributor.id.to_s)
        expect(form.css('input[name="user[is_admin]"]:not([disabled])')).to be_empty
        expect(form.at_css('#user_is_admin[disabled]')).not_to be_nil
        post '/admin/users', params: { user: fields.merge(parent_id: offered.first) }
        expect(response).to redirect_to('/admin/users')

        get "/admin/users/#{contributor.id}/edit"
        form = Nokogiri::HTML(response.body)
        # An account cannot go under itself.
        expect(form.css('#user_parent_id option').map { |option| [option['value'], option['selected']] })
          .to eq [[editor.id.to_s, 'selected']]
        expect(form.css('input[name="user[is_admin]"]:not([disabled])')).to be_empty
      end
    end

    context 'for an admin' do
      let(:outsider) { create(:user) }

      before { editor.update!(is_admin: true) }

      it 'creates an account with the admin role under any account' do
        post '/admin/users', params: { user: fields.merge(is_admin: '1', parent_id: outsider.id.to_s) }
        expect(response).to redirect_to('/admin/users')
        expect(User.find_by!(email: 'new-account@example.org')).to have_attributes(is_admin: true, parent: outsider)
      end

      it 'gives and takes the admin role, and moves an account under any account' do
        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', is_admin: '1', parent_id: outsider.id.to_s)
        }
        expect(response).to redirect_to('/admin/users')
        expect(contributor.reload).to have_attributes(is_admin: true, parent: outsider)

        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', is_admin: '0', parent_id: outsider.id.to_s)
        }
        expect(response).to redirect_to('/admin/users')
        expect(contributor.reload.is_admin).to be false
      end

      # See #196. A blank Supervisor box means no supervisor.
      it 'keeps the supervisor an account has, or none, when its form is saved as it opens' do
        [editor, nil].each do |parent|
          contributor.update!(parent: parent)
          get "/admin/users/#{contributor.id}/edit"
          patch "/admin/users/#{contributor.id}", params: {
            user: fields.merge(email: 'contributor@example.org', parent_id: supervisor_sent)
          }
          expect(response).to redirect_to('/admin/users')
          expect(contributor.reload.parent).to eq(parent)
        end
      end

      it 'starts the new account form under the admin' do
        get '/admin/users/new'
        post '/admin/users', params: { user: fields.merge(parent_id: supervisor_sent) }
        expect(response).to redirect_to('/admin/users')
        expect(User.find_by!(email: 'new-account@example.org').parent).to eq editor
      end

      it 'gets forms that offer every account as supervisor and an Admin box that works' do
        outsider
        get '/admin/users/new'
        form = Nokogiri::HTML(response.body)
        expect(form.css('#user_parent_id option').map { |option| option['value'] })
          .to include(editor.id.to_s, contributor.id.to_s, outsider.id.to_s)
        expect(form.at_css('#user_is_admin')['disabled']).to be_nil

        get "/admin/users/#{contributor.id}/edit"
        form = Nokogiri::HTML(response.body)
        expect(form.css('#user_parent_id option').map { |option| option['value'] })
          .to include(editor.id.to_s, outsider.id.to_s)
        expect(form.at_css('#user_is_admin')['disabled']).to be_nil
      end
    end

    # Only an admin edits an admin's account, wherever it is in the tree.
    context "with an admin's account under the Editor" do
      let(:admin_account) { create(:user, parent: editor, is_admin: true, email: 'admin-account@example.org') }

      before { author.update!(user: admin_account) }

      context 'for an Editor who is not an admin' do
        it 'leaves the account out of their list of accounts' do
          get '/admin/users'
          expect(response).to have_http_status(:ok)
          links = Nokogiri::HTML(response.body).css('td.actions a[href$="/edit"]').map { |link| link['href'] }
          expect(links).to eq ["/admin/users/#{contributor.id}/edit"]
        end

        it "does not open the account's form" do
          get "/admin/users/#{admin_account.id}/edit"
          expect(response).to redirect_to('/admin/users')
        end

        it 'does not change the account' do
          patch "/admin/users/#{admin_account.id}", params: { user: fields.merge(email: 'changed@example.org') }
          expect(admin_account.reload.email).to eq 'admin-account@example.org'
          expect(response).to redirect_to('/admin/users')
        end

        it 'does not take the admin role from the account' do
          patch "/admin/users/#{admin_account.id}", params: {
            user: fields.merge(email: 'admin-account@example.org', is_admin: '0')
          }
          expect(admin_account.reload.is_admin).to be true
          expect(response).to redirect_to('/admin/users')
        end

        it 'does not mail the account a password reset' do
          admin_account
          expect { patch "/admin/users/#{admin_account.id}", params: { user: { force_password_reset: 'true' } } }
            .not_to(change { ActionMailer::Base.deliveries.size })
          expect(admin_account.reload.reset_password_token).to be_nil
          expect(response).to redirect_to('/admin/users')
        end

        it 'does not delete the account' do
          delete "/admin/users/#{admin_account.id}"
          expect(User.exists?(admin_account.id)).to be true
          expect(response).to redirect_to('/admin/users')
        end

        it "does not move the account's author to an account under them" do
          patch "/admin/users/#{contributor.id}", params: {
            user: fields.merge(email: 'contributor@example.org', author_id: author.id.to_s)
          }
          expect(author.reload.user).to eq admin_account
          expect(response).to have_http_status(:ok)
          expect(error_shown).to eq [
            'That author is linked to an account you may not edit. Choose another author, or ask an admin to move it.'
          ]
        end
      end

      it 'lets an admin list, open and change the account, move its author, and delete it' do
        editor.update!(is_admin: true)
        get '/admin/users'
        expect(response.body).to include(%(href="/admin/users/#{admin_account.id}/edit"))
        get "/admin/users/#{admin_account.id}/edit"
        expect(response).to have_http_status(:ok)

        patch "/admin/users/#{contributor.id}", params: {
          user: fields.merge(email: 'contributor@example.org', author_id: author.id.to_s)
        }
        expect(response).to redirect_to('/admin/users')
        expect(author.reload.user).to eq contributor

        patch "/admin/users/#{admin_account.id}", params: { user: fields.merge(email: 'changed@example.org') }
        expect(response).to redirect_to('/admin/users')
        expect(admin_account.reload).to have_attributes(email: 'changed@example.org', is_admin: true)

        delete "/admin/users/#{admin_account.id}"
        expect(response).to redirect_to('/admin/users')
        expect(User.exists?(admin_account.id)).to be false
      end
    end

    it 'deletes an account' do
      account = create(:user, parent: editor)
      delete "/admin/users/#{account.id}"
      expect(response).to redirect_to('/admin/users')
      expect(User.exists?(account.id)).to be false
    end
  end

  describe '/admin/documents' do
    let(:document) { Document.find_by!(title: 'Example Historical Primary Sources') }
    let(:fields) do
      {
        title: 'Example New Document', document_style: 'noscan',
        document_type_id: DocumentType.find_by!(name: 'Qurʾān').id.to_s,
        # The author, editor and translator boxes take ids, or a new name
        # that the controller saves as a new record.
        author_ids: ['', Author.find_by!(name: 'Example Author').id.to_s, 'Example New Author'],
        editor_ids: [''], translator_ids: ['', 'Example Translator'],
        gregorian_year: '1990', gregorian_month: '5', gregorian_day: '17',
        contributor_ids: [editor.id.to_s], summary: '<p>An invented summary.</p>',
        reference_type_id: ReferenceType.find_by!(name: 'Book').id.to_s,
        alternate_authors: 'Author, Example', alternate_titles: 'An Example Document, Long Form',
        alternate_editors: '', alternate_translators: '', publisher_location: 'Cambridge',
        publisher: 'Example Press', alternate_years: '1410 AH', volume_count: '2',
        source_name: 'Example Source', source_url: 'example.org/source', permission_giver: 'Example Library',
        citation: 'Example citation', topic_ids: ['', Topic.first.id.to_s], theme_ids: [''],
        region_ids: ['', Region.find_by!(name: 'Asia').id.to_s], era_ids: [''],
        language_id: Language.find_by!(name: 'Arabic').id.to_s, tag_ids: [''],
        referenced_document_ids: ['', document.id.to_s], content_password: ''
      }
    end

    def expect_document(saved)
      expect(saved).to have_attributes(
        title: 'Example New Document', document_style: 'noscan', document_type: DocumentType.find_by!(name: 'Qurʾān'),
        gregorian_year: 1990, gregorian_month: 5, gregorian_day: 17, summary: '<p>An invented summary.</p>',
        reference_type: ReferenceType.find_by!(name: 'Book'), alternate_authors: 'Author, Example',
        alternate_titles: 'An Example Document, Long Form', publisher_location: 'Cambridge',
        publisher: 'Example Press', alternate_years: '1410 AH', volume_count: 2, source_name: 'Example Source',
        source_url: 'http://example.org/source', permission_giver: 'Example Library', citation: 'Example citation',
        language: Language.find_by!(name: 'Arabic'), use_content_password: false
      )
      expect(saved.authors.map(&:name)).to contain_exactly('Example Author', 'Example New Author')
      expect(saved.translators.map(&:name)).to eq ['Example Translator']
      expect(saved.contributors).to eq [editor]
      expect(saved.topics).to eq [Topic.first]
      expect(saved.regions).to eq [Region.find_by!(name: 'Asia')]
      expect(saved.referenced_documents).to eq [document]
    end

    def create_document
      post '/admin/documents', params: {
        commit: 'Save and return to menu', document: fields.merge(body_attributes: { text: '<p>Invented content.</p>' })
      }
      Document.find_by!(title: 'Example New Document')
    end

    it 'creates a document' do
      saved = create_document
      expect(response).to redirect_to('/admin/documents/unpublished')
      expect_document saved
      expect(saved).to have_attributes(user: editor, published: false)
    end

    it 'keeps the content typed into a new document' do
      expect(create_document.body.text).to eq '<p>Invented content.</p>'
    end

    # The edit form shows a content box only for a document with a body.
    it 'gives a new document a body when the form sends no content' do
      post '/admin/documents', params: { commit: 'Save and return to menu', document: fields }
      saved = Document.find_by!(title: 'Example New Document')
      expect(saved.body.text).to be_nil
      get "/admin/documents/#{saved.id}/edit"
      expect(response.body).to include('id="document_body_attributes_text"')
    end

    it 'updates a document' do
      body = document.create_body!(text: '<p>Old content.</p>')
      patch "/admin/documents/#{document.id}", params: {
        commit: 'Save and return to menu',
        document: fields.merge(body_attributes: { id: body.id.to_s, text: '<p>New content.</p>' })
      }
      expect(response).to redirect_to('/admin/documents/published')
      expect_document document.reload
      expect(body.reload.text).to eq '<p>New content.</p>'
    end

    it 'unpublishes and publishes a document from the buttons on the lists' do
      patch "/admin/documents/#{document.id}", params: { document: { published: 'false' } }
      expect(response).to redirect_to('/admin/documents/published')
      expect(document.reload.published).to be false

      patch "/admin/documents/#{document.id}", params: { document: { published: 'true' } }
      expect(response).to redirect_to('/admin/documents/unpublished')
      expect(document.reload.published).to be true
      expect(document.published_at).to be_within(1.minute).of(Time.current)
    end

    # Publishing changes no content, so the buttons leave the review mark
    # alone, whoever clicks them. See #140.
    { 'a reviewer' => true, 'an Editor who may not review' => false }.each do |who, admin|
      it "keeps a document reviewed when #{who} unpublishes and publishes it from a button" do
        editor.update!(is_admin: admin)
        document.update!(reviewed: true, reviewing_user: editor)
        patch "/admin/documents/#{document.id}", params: { document: { published: 'false' } }
        patch "/admin/documents/#{document.id}", params: { document: { published: 'true' } }
        # The Publish button on the page of a document that references it.
        patch "/admin/documents/#{document.id}", params: { document: { published: 'false' } }
        patch "/admin/documents/#{document.id}", params: { document: { document_show_page: 'true', published: 'true' } }
        expect(document.reload).to have_attributes(published: true, reviewed: true)
        expect(document.document_reviews.map(&:user)).to eq [editor]
      end
    end

    # The sender chooses which fields to send, so only a request with
    # nothing but the buttons' fields counts as one of the buttons.
    it 'sends a document back for review when an Editor who may not review changes its title and nothing else' do
      editor.update!(is_admin: false)
      document.update!(reviewed: true, reviewing_user: editor)
      patch "/admin/documents/#{document.id}", params: { document: { title: 'Example New Title' } }
      expect(document.reload).to have_attributes(title: 'Example New Title', reviewed: false)
    end

    it 'keeps a document behind its password when a list button unpublishes it' do
      document.update!(use_content_password: true, content_password: 'example1')
      patch "/admin/documents/#{document.id}", params: { document: { published: 'false' } }
      expect(document.reload).to have_attributes(published: false, use_content_password: true)
    end

    # The form shows this Editor no password box, or a disabled one on a
    # protected document, but it always sends the hidden content_password
    # field.
    it 'leaves the password alone for an Editor who may not set passwords' do
      document.update!(use_content_password: true, content_password: 'example1')
      patch "/admin/documents/#{document.id}", params: { document: fields.merge(content_password: '') }
      expect(document.reload).to have_attributes(use_content_password: true, content_password: 'example1')

      document.update!(use_content_password: false, content_password: nil)
      patch "/admin/documents/#{document.id}", params: {
        document: fields.merge(use_content_password: '1', content_password: 'example2')
      }
      expect(document.reload).to have_attributes(use_content_password: false, content_password: nil)
    end

    context 'for an Editor who may set passwords' do
      before { editor.update!(is_password_protector: true) }

      # The form has a copy of the box for each document style, and the
      # last copy wins even when the Editor ticked the other. Ticking puts
      # the password in the hidden content_password field.
      it 'turns the password on when the box is ticked' do
        patch "/admin/documents/#{document.id}", params: {
          document: fields.merge(use_content_password: '0', content_password: 'example1')
        }
        expect(document.reload).to have_attributes(use_content_password: true, content_password: 'example1')
      end

      it 'turns the password off when the box is unticked' do
        document.update!(use_content_password: true, content_password: 'example1')
        patch "/admin/documents/#{document.id}", params: {
          document: fields.merge(use_content_password: '1', content_password: '')
        }
        expect(document.reload.use_content_password).to be false
      end

      it 'keeps a document behind its password when the list buttons unpublish and publish it' do
        document.update!(use_content_password: true, content_password: 'example1')
        patch "/admin/documents/#{document.id}", params: { document: { published: 'false' } }
        patch "/admin/documents/#{document.id}", params: { document: { published: 'true' } }
        expect(document.reload).to have_attributes(
          published: true, use_content_password: true, content_password: 'example1'
        )
      end
    end

    it 'records who marked a document reviewed' do
      # Only an Editor who is also an admin sees the box.
      editor.update!(is_admin: true)
      patch "/admin/documents/#{document.id}", params: { document: fields.merge(reviewed: '1') }
      expect(document.reload.reviewed).to be true
      expect(document.document_reviews.map(&:user)).to eq [editor]
    end

    it 'records who marked a new document reviewed' do
      editor.update!(is_admin: true)
      post '/admin/documents', params: { commit: 'Save and return to menu', document: fields.merge(reviewed: '1') }
      saved = Document.find_by!(title: 'Example New Document')
      expect(saved.reviewed).to be true
      expect(saved.document_reviews.map(&:user)).to eq [editor]
    end

    # The form hides the box from this Editor, who is not an admin.
    context 'for an Editor who may not review' do
      it 'does not mark a document reviewed on update' do
        patch "/admin/documents/#{document.id}", params: { document: fields.merge(reviewed: '1') }
        expect(document.reload.reviewed).to be false
        expect(document.document_reviews).to be_empty
      end

      it 'does not mark a new document reviewed' do
        post '/admin/documents', params: { commit: 'Save and return to menu', document: fields.merge(reviewed: '1') }
        saved = Document.find_by!(title: 'Example New Document')
        expect(saved.reviewed).to be false
        expect(saved.document_reviews).to be_empty
      end

      # Their edit sends the document back for review. Past reviews stay.
      it 'clears the reviewed flag of a document it edits and keeps its reviews' do
        document.update!(reviewed: true, reviewing_user: editor)
        patch "/admin/documents/#{document.id}", params: { document: fields }
        expect(document.reload.reviewed).to be false
        expect(document.document_reviews.map(&:user)).to eq [editor]
      end
    end

    it 'deletes a document' do
      delete "/admin/documents/#{document.id}"
      expect(response).to redirect_to('/admin/documents/published')
      expect(Document.exists?(document.id)).to be false
    end
  end
end
