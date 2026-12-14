require 'rails_helper'

# Search against a real Solr: what a Reader finds on the search page and on
# contributor and project pages, and the rows of the admin document tables.
# The :solr tag gives each example an empty index; see rails_helper.rb.
RSpec.describe 'Search', :solr, type: :request do
  # An admin Editor: the admin tables show such a user every document.
  let(:editor) { create(:user, is_editor: true, is_admin: true, accepted_terms: true) }

  # Saves a published document, which indexes it.
  def document(title, **attrs)
    create(:document, title: title, summary: 'An invented document.', published: true, **attrs)
  end

  # Commits what the example indexed, as the end of a request does in the
  # app, then returns the result titles of a page, in order.
  def titles(path, **params)
    Sunspot.commit
    get path, params: params
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body).css('.result-list .result h2 a').map(&:text)
  end

  describe 'a document on the search page' do
    let!(:treatise) do
      document('Treatise on Inheritance', body: Body.new(text: '<p>The estate passes to the heirs.</p>'))
    end

    before { document('Manual of Prayer') }

    it 'is found by a word of its title or of its text' do
      expect(titles('/search', q: 'inheritance')).to eq ['Treatise on Inheritance']
      expect(titles('/search', q: 'heirs')).to eq ['Treatise on Inheritance']
      expect(titles('/search', q: '')).to contain_exactly('Treatise on Inheritance', 'Manual of Prayer')
    end

    it 'is found by the text of its pages when it is a scan' do
      page = Page.new(number: 1, body: Body.new(text: 'A waqf for the mosque.'))
      document('Register of Endowments', document_style: 'scan', pages: [page])
      # Results show the first page's thumbnail. Set the stored file name
      # directly, so no real image is needed.
      page.update_column(:image, 'scan.png')
      expect(titles('/search', q: 'mosque')).to eq ['Register of Endowments']
    end

    # See #138: a first page without an image made the results answer 500.
    it 'is listed with the image of the first page that has one' do
      pages = [1, 2].map { |number| Page.new(number: number, body: Body.new(text: 'A waqf for the mosque.')) }
      document('Register of Endowments', document_style: 'scan', pages: pages)
      expect(titles('/search', q: 'mosque')).to eq ['Register of Endowments']
      expect(Nokogiri::HTML(response.body).at_css('.result-thumbnail img')).to be_nil

      pages.last.update_column(:image, 'scan.png')
      expect(titles('/search', q: 'mosque')).to eq ['Register of Endowments']
      thumbnail = Nokogiri::HTML(response.body).at_css('.result-thumbnail img')
      expect(thumbnail['src']).to eq pages.last.reload.image.thumb.url
    end

    it 'is found by its new title, and not its old one, once an Editor changes it' do
      sign_in editor
      patch "/admin/documents/#{treatise.id}", params: { document: { title: 'Treatise on Bequests' } }
      expect(response).to redirect_to('/admin/documents/published')
      expect(titles('/search', q: 'bequests')).to eq ['Treatise on Bequests']
      expect(titles('/search', q: 'inheritance')).to eq []
    end

    it 'leaves the results when an Editor unpublishes it' do
      sign_in editor
      patch "/admin/documents/#{treatise.id}", params: { document: { published: '0' } }
      expect(titles('/search', q: 'inheritance')).to eq []
      expect(titles('/search', q: '')).to eq ['Manual of Prayer']
    end

    it 'leaves the results when an Editor deletes it' do
      sign_in editor
      delete "/admin/documents/#{treatise.id}"
      expect(titles('/search', q: 'inheritance')).to eq []
      expect(titles('/search', q: '')).to eq ['Manual of Prayer']
    end

    it 'is never listed while unpublished' do
      document('Draft Fatwa', published: false)
      expect(titles('/search', q: 'fatwa')).to eq []
    end
  end

  describe 'the pages of the search page' do
    # See #209: a page number below 1, one that is not a number, or one too
    # large for Solr answered 500.
    it 'show the first page for a page number below 1 or not a number, and none past the last' do
      (1..21).each { |n| document(format('Deed %02d', n)) }
      first = titles('/search', q: '')
      expect(first.length).to eq 20
      %w[0 abc -1].each do |page|
        expect(titles('/search', q: '', page: page)).to eq(first), "page #{page}"
      end
      expect(titles('/search', q: '', page: 3)).to eq []
      expect(titles('/search', q: '', page: 10**12)).to eq []
    end
  end

  describe 'filters on the search page' do
    let!(:deed) do
      document('Waqf Deed',
               authors: [Author.create!(name: 'Zubayr')], topics: [Topic.create!(name: 'Endowments')],
               themes: [Theme.create!(name: 'Property')], regions: [Region.create!(name: 'Anatolia')],
               eras: [Era.create!(name: 'Ottomans')], gregorian_year: 1850, gregorian_month: 6, gregorian_day: 15)
    end
    let!(:fatwa) do
      document('Fatwa on Coinage',
               authors: [Author.create!(name: 'Ahmad')], topics: [Topic.create!(name: 'Money')],
               themes: [Theme.create!(name: 'Commerce')], regions: [Region.create!(name: 'Egypt')],
               eras: [Era.create!(name: 'Khedivate')], gregorian_year: 1950, gregorian_month: 6, gregorian_day: 15)
    end

    it 'find both documents when none is set' do
      expect(titles('/search', q: 'invented')).to contain_exactly('Waqf Deed', 'Fatwa on Coinage')
    end

    # The checkboxes and the contributor list send ids as lists.
    {
      'document type' => ->(doc) { { document_type: [doc.document_type_id] } },
      'language' => ->(doc) { { language: [doc.language_id] } },
      'contributor' => ->(doc) { { contributor: doc.contributor_ids } },
      'topic' => ->(doc) { { topic: doc.topic_ids } },
      'theme' => ->(doc) { { theme: doc.theme_ids } },
      'region' => ->(doc) { { region: doc.region_ids } },
      'era' => ->(doc) { { era: doc.era_ids } }
    }.each do |name, filter|
      it "narrow the results by #{name}" do
        expect(titles('/search', q: 'invented', **filter.call(deed))).to eq ['Waqf Deed']
        expect(titles('/search', q: 'invented', **filter.call(fatwa))).to eq ['Fatwa on Coinage']
      end
    end

    # Each checked box adds an id to its list, and a document needs only one
    # of them.
    it 'find the documents of any id when a filter lists several' do
      document('Letter to the Qadi')
      expect(titles('/search', q: '', topic: deed.topic_ids + fatwa.topic_ids))
        .to contain_exactly('Waqf Deed', 'Fatwa on Coinage')
      expect(titles('/search', q: '', language: [deed.language_id, fatwa.language_id]))
        .to contain_exactly('Waqf Deed', 'Fatwa on Coinage')
    end

    it 'narrow the results by CE dates, written mm/dd/yyyy' do
      expect(titles('/search', q: '', date_format: 'ce', date_from: '01/01/1900', date_to: '12/31/1999'))
        .to eq ['Fatwa on Coinage']
      expect(titles('/search', q: '', date_format: 'ce', date_from: '01/01/1800', date_to: '06/15/1850'))
        .to eq ['Waqf Deed']
    end

    it 'narrow the results by AH dates, written yyyy/mm/dd' do
      # 15 June 1850 and 15 June 1950 fall in AH 1266 and AH 1369.
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1300/01/01', date_to: '1399/12/29'))
        .to eq ['Fatwa on Coinage']
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1200/01/01', date_to: '1266/12/29'))
        .to eq ['Waqf Deed']
    end

    it 'keep a document dated on the first or the last day of the range' do
      expect(titles('/search', q: '', date_format: 'ce', date_from: '06/15/1950', date_to: '06/15/1950'))
        .to eq ['Fatwa on Coinage']
      # 15 June 1950 is 1 Ramadan 1369.
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1369/09/01', date_to: '1369/09/01'))
        .to eq ['Fatwa on Coinage']
    end

    # A document's date keeps the Julian calendar before 1582, so one can
    # be dated 29 February 1500. The index holds that day as 1 March, and
    # the bound rolls the same way.
    it 'find a document dated on a Julian leap day' do
      document('Deed of the Leap Day', gregorian_year: 1500, gregorian_month: 2, gregorian_day: 29)
      expect(titles('/search', q: '', date_format: 'ce', date_from: '02/29/1500', date_to: '02/29/1500'))
        .to eq ['Deed of the Leap Day']
    end

    it 'leave out a document dated the day before or after the range' do
      expect(titles('/search', q: '', date_format: 'ce', date_from: '06/16/1950', date_to: '06/16/1950')).to eq []
      expect(titles('/search', q: '', date_format: 'ce', date_from: '06/14/1950', date_to: '06/14/1950')).to eq []
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1369/09/02', date_to: '1369/09/02')).to eq []
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1369/08/29', date_to: '1369/08/29')).to eq []
    end

    # see #147: most of these answered 500.
    it 'leave out a From or To date that is not a date, and keep the other' do
      ['02/30/1950', '13/01/1950', '01/01/0', '01//1950', 'ab/cd/1950', '01/01/1950/1', '01/01/1950/', '01/01/1950//', '1950', '01/01/10000'].each do |date|
        expect(titles('/search', q: '', date_format: 'ce', date_from: date, date_to: '12/31/1900')).to eq ['Waqf Deed']
        expect(titles('/search', q: '', date_format: 'ce', date_from: '01/01/1900', date_to: date)).to eq ['Fatwa on Coinage']
      end
      ['1369/13/01', '1369/09/31', '0/09/01', '1369//01', '1369/ab/01', '1369/09', '1369/09/01/'].each do |date|
        expect(titles('/search', q: '', date_format: 'ah', date_from: date, date_to: '1300/01/01')).to eq ['Waqf Deed']
        expect(titles('/search', q: '', date_format: 'ah', date_from: '1300/01/01', date_to: date)).to eq ['Fatwa on Coinage']
      end
    end

    # The index holds an AH date as a time made of its Hijri numbers, and no
    # February has a 30th. The comments give each document's AH date.
    it 'find a document on the 29th of the second AH month, and take the 30th as its end' do
      document('Deed of the 29th', gregorian_year: 2018, gregorian_month: 11, gregorian_day: 7) # 1440/02/29
      document('Deed of the 1st', gregorian_year: 2018, gregorian_month: 11, gregorian_day: 8) # 1440/03/01
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1440/02/29', date_to: '1440/02/29'))
        .to eq ['Deed of the 29th']
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1440/02/30', date_to: '1440/02/30')).to eq []
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1440/02/01', date_to: '1440/02/30'))
        .to eq ['Deed of the 29th']
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1440/02/30', date_to: '1440/03/30'))
        .to eq ['Deed of the 1st']
    end

    # 1441 is not a leap year, so the index holds 1441/02/29 as 1 March,
    # the same time as 1441/03/01.
    it 'find a document on the 29th of the second AH month when that February has 28 days' do
      document('Deed of the 29th', gregorian_year: 2019, gregorian_month: 10, gregorian_day: 27) # 1441/02/29
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1441/02/29', date_to: '1441/02/29'))
        .to eq ['Deed of the 29th']
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1441/02/01', date_to: '1441/02/28')).to eq []
    end

    it 'sort the results by date or by author' do
      expect(titles('/search', q: '', sort: 'oldest')).to eq ['Waqf Deed', 'Fatwa on Coinage']
      expect(titles('/search', q: '', sort: 'recent')).to eq ['Fatwa on Coinage', 'Waqf Deed']
      expect(titles('/search', q: '', sort: 'author')).to eq ['Fatwa on Coinage', 'Waqf Deed']
    end

    # Years before 1000 and before the calendar reform of 1582, beside one
    # after 1970. The comments give each document's AH date.
    it 'sort and narrow by date across early and recent years' do
      document('Early Letter', gregorian_year: 800, gregorian_month: 6, gregorian_day: 15) # 184/05/19
      document('Old Register', gregorian_year: 1500, gregorian_month: 6, gregorian_day: 15) # 905/11/19
      document('Recent Ruling', gregorian_year: 2001, gregorian_month: 9, gregorian_day: 9) # 1422/06/22
      oldest_first = ['Early Letter', 'Old Register', 'Waqf Deed', 'Fatwa on Coinage', 'Recent Ruling']
      expect(titles('/search', q: '', sort: 'oldest')).to eq oldest_first
      expect(titles('/search', q: '', sort: 'recent')).to eq oldest_first.reverse
      expect(titles('/search', q: '', date_format: 'ce', date_from: '01/01/0600', date_to: '12/31/1581'))
        .to contain_exactly('Early Letter', 'Old Register')
      expect(titles('/search', q: '', date_format: 'ah', date_from: '0100/01/01', date_to: '0999/12/29'))
        .to contain_exactly('Early Letter', 'Old Register')
    end

    # See #193: the index held an AH year below 100 as 19xx or 20xx, so 81
    # was 1981 and 9 was 2009. The comments give each document's AH date.
    # The year 9 has no 29 February, so that day is held as 1 March, and
    # the bound rolls the same way.
    it 'find a document of the first AH century by its AH date, and not in the 1900s', :aggregate_failures do
      document('First Century Letter', gregorian_year: 700, gregorian_month: 6, gregorian_day: 15) # 81/04/23
      document('Early Treaty', gregorian_year: 630, gregorian_month: 6, gregorian_day: 15) # 9/02/29
      expect(titles('/search', q: '', date_format: 'ah', date_from: '0081/04/23', date_to: '0081/04/23'))
        .to eq ['First Century Letter']
      expect(titles('/search', q: '', date_format: 'ah', date_from: '0009/02/29', date_to: '0009/02/29'))
        .to eq ['Early Treaty']
      expect(titles('/search', q: '', date_format: 'ah', date_from: '0001/01/01', date_to: '0099/12/29'))
        .to contain_exactly('First Century Letter', 'Early Treaty')
      expect(titles('/search', q: '', date_format: 'ah', date_from: '1900/01/01', date_to: '2099/12/29')).to eq []
    end

    # A CE date before the Hijra gives an AH year of zero or less. The
    # index held the year 0 as 2000.
    it 'keep a document dated before the Hijra before AH 1', :aggregate_failures do
      document('Old Inscription', gregorian_year: 500, gregorian_month: 6, gregorian_day: 15) # -125/03/02
      document('Letter of the Year Before', gregorian_year: 622, gregorian_month: 1, gregorian_day: 1) # 0/06/13
      expect(titles('/search', q: '', date_format: 'ah', date_to: '0001/01/01'))
        .to contain_exactly('Old Inscription', 'Letter of the Year Before')
      expect(titles('/search', q: '', date_format: 'ah', date_from: '0001/01/01'))
        .to contain_exactly('Waqf Deed', 'Fatwa on Coinage')
    end
  end

  describe 'the admin document tables' do
    # Saved first, so it was updated least recently.
    let!(:deed) do
      document('Waqf Deed',
               publisher: 'Bursa Court', tags: [Tag.create!(name: 'deed')],
               topics: [Topic.create!(name: 'Endowments')], regions: [Region.create!(name: 'Anatolia')])
    end

    before do
      document('Fatwa on Coinage', publisher: 'Azhar Press')
      document('Letter to the Qadi', publisher: 'City Archive')
      document('Sermon on Charity', publisher: 'Damascus Library')
      document('Draft Treatise', published: false)
      sign_in editor
    end

    # The table's JSON for its default query: the first ten rows by title.
    def table(list, **params)
      Sunspot.commit
      get "/admin/documents/#{list}.json", params: {
        sEcho: 3, iDisplayStart: 0, iDisplayLength: 10, iSortCol_0: 0, sSortDir_0: 'asc'
      }.merge(params)
      expect(response).to have_http_status(:ok)
      response.parsed_body
    end

    def rows(list, **params)
      table(list, **params)['aaData'].map(&:first)
    end

    it 'list published and unpublished documents apart' do
      expect(table('published')).to include('sEcho' => 3, 'iTotalRecords' => 4, 'iTotalDisplayRecords' => 4)
      expect(rows('published')).to eq ['Fatwa on Coinage', 'Letter to the Qadi', 'Sermon on Charity', 'Waqf Deed']
      expect(table('unpublished')).to include('iTotalRecords' => 1, 'iTotalDisplayRecords' => 1)
      expect(rows('unpublished')).to eq ['Draft Treatise']
    end

    it 'fill a row with the columns the table heads name' do
      row = table('published', sSearch: 'waqf')['aaData'].first
      expect(row.first(7)).to eq ['Waqf Deed', 'Bursa Court', 'deed', 'Endowments', 'John Al Doe',
                                  deed.language.name, 'Anatolia']
      expect(row[9]).to include(%(href="/admin/documents/#{deed.id}/edit"))
    end

    it 'page through the rows' do
      expect(table('published', iDisplayStart: 2, iDisplayLength: 2)).to include('iTotalDisplayRecords' => 4)
      expect(rows('published', iDisplayStart: 2, iDisplayLength: 2)).to eq ['Sermon on Charity', 'Waqf Deed']
    end

    it 'sort the rows by a column, either way' do
      expect(rows('published', sSortDir_0: 'desc'))
        .to eq ['Waqf Deed', 'Sermon on Charity', 'Letter to the Qadi', 'Fatwa on Coinage']
      expect(rows('published', iSortCol_0: 1))
        .to eq ['Fatwa on Coinage', 'Waqf Deed', 'Letter to the Qadi', 'Sermon on Charity']
      expect(rows('published', iSortCol_0: 8, sSortDir_0: 'desc'))
        .to eq ['Sermon on Charity', 'Letter to the Qadi', 'Fatwa on Coinage', 'Waqf Deed']
    end

    it 'sort the rows by the Reviewed column' do
      deed.update_column(:reviewed, true)
      expect(rows('published', iSortCol_0: 7).last).to eq 'Waqf Deed'
      expect(rows('published', iSortCol_0: 7, sSortDir_0: 'desc').first).to eq 'Waqf Deed'
    end

    it 'search the rows' do
      expect(table('published', sSearch: 'coinage')).to include('iTotalRecords' => 4, 'iTotalDisplayRecords' => 1)
      expect(rows('published', sSearch: 'coinage')).to eq ['Fatwa on Coinage']
    end

    it 'show an Editor who is not an admin only the documents they added or contributed' do
      own = create(:user, is_editor: true, accepted_terms: true)
      # One they contributed to but did not add, and one they added but did
      # not contribute to.
      document('Notes on Charity', user: create(:user), contributors: [own])
      document('Copied Fatwa', user: own)
      sign_in own
      expect(rows('published')).to eq ['Copied Fatwa', 'Notes on Charity']
    end

    it 'keep every document, once, when sorted by any column', :aggregate_failures do
      # Two of each, which a join would list twice.
      document('Register of Waqfs',
               tags: [Tag.create!(name: 'court'), Tag.create!(name: 'waqf')],
               topics: [Topic.create!(name: 'Courts'), Topic.create!(name: 'Waqfs')],
               regions: [Region.create!(name: 'Cairo'), Region.create!(name: 'Damascus')],
               contributors: [create(:user), create(:user)])
      every = rows('published')
      (0..8).each do |column|
        %w[asc desc].each do |direction|
          # Two rows to a page, so that a document listed on two pages shows.
          pages = [0, 2, 4].map do |start|
            table('published', iSortCol_0: column, sSortDir_0: direction, iDisplayStart: start, iDisplayLength: 2)
          end
          counts = pages.map { |page| page['iTotalDisplayRecords'] }
          listed = pages.flat_map { |page| page['aaData'].map(&:first) }
          expect([counts, listed.sort]).to eq([[5, 5, 5], every.sort]),
                                           "sorted by column #{column} #{direction}: #{counts} #{listed}"
        end
      end
    end

    # A document sorts by the first of its topics alphabetically. Those with
    # none sort last, or first when descending. Rows that tie keep the order
    # the documents were added in.
    it 'sort the rows by the first topic of each' do
      document('Register of Waqfs', topics: [Topic.create!(name: 'Courts'), Topic.create!(name: 'Waqfs')])
      expect(rows('published', iSortCol_0: 3))
        .to eq ['Register of Waqfs', 'Waqf Deed', 'Fatwa on Coinage', 'Letter to the Qadi', 'Sermon on Charity']
      expect(rows('published', iSortCol_0: 3, sSortDir_0: 'desc'))
        .to eq ['Sermon on Charity', 'Letter to the Qadi', 'Fatwa on Coinage', 'Waqf Deed', 'Register of Waqfs']
    end
  end

  describe 'a contributor page' do
    let(:contributor) { create(:user, first_name: 'Layla', last_name: 'Hasan') }

    it 'lists the published documents the contributor contributed' do
      document('Waqf Deed', contributors: [contributor])
      document('Fatwa on Coinage', contributors: [contributor])
      document('Draft Treatise', contributors: [contributor], published: false)
      document('Letter to the Qadi')
      expect(titles("/contributors/#{contributor.id}")).to contain_exactly('Waqf Deed', 'Fatwa on Coinage')
    end

    context 'whose user has an author record' do
      let(:author) { Author.create!(name: 'Layla Hasan', user: contributor) }

      it 'lists the documents written or edited under the contributor name' do
        document('Commentary on a Register', authors: [author])
        document('Edited Sermons', editors: [Editor.create!(name: 'Layla Hasan')])
        document('Letter to the Qadi')
        expect(titles("/contributors/#{contributor.id}")).to contain_exactly('Commentary on a Register', 'Edited Sermons')
      end

      it 'lists the documents those writings reference, and not the documents that reference them' do
        source = document('Court Register')
        writing = document('Commentary on a Register', authors: [author], referenced_documents: [source])
        document('Reply to the Commentary', referenced_documents: [writing])
        expect(titles("/contributors/#{contributor.id}")).to contain_exactly('Commentary on a Register', 'Court Register')
      end

      it 'lists the writings of the author record when its name is not the contributor name' do
        document('Commentary on a Register', authors: [Author.create!(name: 'L. Hasan', user: contributor)])
        document('Letter to the Qadi')
        expect(titles("/contributors/#{contributor.id}")).to eq ['Commentary on a Register']
      end
    end

    # See #209: the page listed every document at once. Load More must list
    # the rest of the same documents, which include those found only by the
    # contributor name.
    it 'lists twenty documents to a page, and Load More lists the rest of them' do
      contributed = (1..21).map { |n| document(format('Deed %02d', n), contributors: [contributor]).title }
      # Solr lists documents of equal score in the order it indexed them, so
      # these two, saved last, fall on the second page.
      by_name = [document('Edited Sermons', editors: [Editor.create!(name: 'Layla Hasan')]).title,
                 document('Commentary on a Register', authors: [Author.create!(name: 'Layla Hasan')]).title]

      first = titles("/contributors/#{contributor.id}")
      html = Nokogiri::HTML(response.body)
      expect(first.length).to eq 20
      expect(html.at_css('.result-count .count').text).to eq '23 results'

      rest = titles(html.at_css('.more-results a')['href'])
      expect(rest).to include(*by_name)
      expect(Nokogiri::HTML(response.body).at_css('.more-results')).to be_nil
      expect(first + rest).to match_array(contributed + by_name)
    end

    # As on the search page.
    it 'shows the first page for a page number below 1 or not a number, and none past the last' do
      (1..21).each { |n| document(format('Deed %02d', n), contributors: [contributor]) }
      first = titles("/contributors/#{contributor.id}")
      expect(first.length).to eq 20
      # The list and the hash are what page[]=2 and page[a]=2 send.
      ['0', 'abc', '-1', ['2'], { 'a' => '2' }].each do |page|
        expect(titles("/contributors/#{contributor.id}", page: page)).to eq(first), "page #{page.inspect}"
      end
      expect(titles("/contributors/#{contributor.id}", page: 3)).to eq []
      expect(titles("/contributors/#{contributor.id}", page: 10**12)).to eq []
    end
  end

  describe 'a project page' do
    let(:project) { Project.create!(name: 'Endowments', description: '<p>About endowments.</p>', published: true) }
    let(:topic) { Topic.create!(name: 'Endowments') }
    let(:region) { Region.create!(name: 'Anatolia') }

    # With an empty query, as the admin form saves one.
    def named_filter(**attrs)
      NamedFilter.create!(name: 'Filter', q: '', project: project, **attrs)
    end

    it 'lists the published documents of its filters, by filter and then by title' do
      named_filter(topic: topic, priority: 1)
      named_filter(region: region, priority: 2)
      document('Waqf Deed', topics: [topic])
      document('Bequest Register', topics: [topic])
      document('Court Record', regions: [region])
      document('Draft Treatise', topics: [topic], published: false)
      document('Letter to the Qadi')
      expect(titles("/projects/#{project.slug}")).to eq ['Bequest Register', 'Waqf Deed', 'Court Record']
    end

    it 'leaves out the documents a filter excludes' do
      deed = document('Waqf Deed', topics: [topic])
      document('Bequest Register', topics: [topic])
      named_filter(topic: topic, named_filter_excluded_documents: [deed])
      expect(titles("/projects/#{project.slug}")).to eq ['Bequest Register']
    end

    # See #194. Sunspot reads an empty id list as any id.
    it 'lists the documents that the selected documents of a filter reference, and none when they reference none' do
      register = document('Bequest Register', topics: [topic])
      deed = document('Waqf Deed', topics: [topic], referenced_documents: [register])
      named_filter(topic: topic, named_filter_documents: [deed])
      expect(titles("/projects/#{project.slug}")).to eq ['Bequest Register']

      deed.update!(referenced_documents: [])
      expect(titles("/projects/#{project.slug}")).to eq []
    end

    it 'lists five documents to a page' do
      named_filter(topic: topic)
      names = %w[Alpha Beta Gamma Delta Epsilon Zeta].map { |name| "Deed #{name}" }
      names.each { |name| document(name, topics: [topic]) }
      expect(titles("/projects/#{project.slug}")).to eq names.sort.first(5)
      expect(titles("/projects/#{project.slug}", page: 2)).to eq names.sort.last(1)
    end

    # See #148. A filter's range keeps both ends, as the search page does.
    it 'lists only the documents inside the CE date range of its filter' do
      named_filter(topic: topic, date_format: 'ce',
                   date_from: Date.new(1900, 1, 1), date_to: Date.new(1950, 6, 15))
      document('Waqf Deed', topics: [topic], gregorian_year: 1850, gregorian_month: 6, gregorian_day: 15)
      document('Bequest Register', topics: [topic], gregorian_year: 1900, gregorian_month: 1, gregorian_day: 1)
      document('Fatwa on Coinage', topics: [topic], gregorian_year: 1950, gregorian_month: 6, gregorian_day: 15)
      document('Court Record', topics: [topic], gregorian_year: 1950, gregorian_month: 6, gregorian_day: 16)
      expect(titles("/projects/#{project.slug}")).to eq ['Bequest Register', 'Fatwa on Coinage']
    end

    it 'reads the date range of an AH filter as AH dates' do
      # 15 June 1950 is 1 Ramadan 1369, and 16 June 1950 is 2 Ramadan.
      named_filter(topic: topic, date_format: 'ah',
                   date_from: Date.new(1300, 1, 1), date_to: Date.new(1369, 9, 1))
      document('Waqf Deed', topics: [topic], gregorian_year: 1850, gregorian_month: 6, gregorian_day: 15)
      document('Fatwa on Coinage', topics: [topic], gregorian_year: 1950, gregorian_month: 6, gregorian_day: 15)
      document('Court Record', topics: [topic], gregorian_year: 1950, gregorian_month: 6, gregorian_day: 16)
      expect(titles("/projects/#{project.slug}")).to eq ['Fatwa on Coinage']
    end

    # A Date has no 5 to 14 October 1582, so the day after a To date of
    # 1582/10/04 was the 15th. The comments give each document's AH date.
    it 'ends an AH range of its filter at the end of its To date, across the CE reform gap' do
      named_filter(topic: topic, date_format: 'ah',
                   date_from: Date.new(1582, 1, 1), date_to: Date.new(1582, 10, 4))
      document('Deed of the 15th', topics: [topic], gregorian_year: 2157, gregorian_month: 2, gregorian_day: 25) # 1582/09/15
      document('Deed of the 10th', topics: [topic], gregorian_year: 2157, gregorian_month: 3, gregorian_day: 20) # 1582/10/10
      expect(titles("/projects/#{project.slug}")).to eq ['Deed of the 15th']
    end

    # As the search page ignores dates under All. Filters saved before the
    # format was a choice can hold dates that nobody chose.
    it 'ignores the date range of a filter with no CE or AH format' do
      filter = named_filter(topic: topic, date_from: Date.new(2017, 9, 29), date_to: Date.new(2017, 9, 29))
      document('Waqf Deed', topics: [topic], gregorian_year: 1850, gregorian_month: 6, gregorian_day: 15)
      document('Fatwa on Coinage', topics: [topic], gregorian_year: 1950, gregorian_month: 6, gregorian_day: 15)
      [nil, '', 'c', 'MyString'].each do |format|
        filter.update!(date_format: format)
        expect(titles("/projects/#{project.slug}")).to eq(['Fatwa on Coinage', 'Waqf Deed']), "format #{format.inspect}"
      end
    end

    # A filter has no sort order of its own. See #148.
    it 'does not take the sort of its sidebar from a filter' do
      named_filter(topic: topic, sort: 'recent')
      titles("/projects/#{project.slug}")
      expect(Nokogiri::HTML(response.body).at_css('select[name=sort] option[selected]')).to be_nil
    end

    # See #138.
    it 'lists a scan whose first page has no image' do
      named_filter(topic: topic)
      document('Register of Endowments', topics: [topic], document_style: 'scan',
                                         pages: [Page.new(number: 1, body: Body.new(text: 'A waqf.'))])
      expect(titles("/projects/#{project.slug}")).to eq ['Register of Endowments']
    end
  end
end
