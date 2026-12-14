# Adds what the browser tests in admin.spec.ts and projects.spec.ts need
# to the seeded dataset. Run it once, after `rake db:seed`:
#
#   bundle exec rails runner tests/e2e/setup.rb
#
# It needs Solr, and Ghostscript for the scan's page images. The documents
# it adds for the admin are unpublished. Those it adds for Load More are
# published, under a contributor of their own. They have no topic, region
# or era, and no text in them says "Example", which the project's filter
# searches for, so they change no list of documents that another test
# checks.
require 'sidekiq/testing'

return if Document.exists?(title: 'Example Scan With Pages')

editor = User.find_by!(email: 'editor@example.org')
# The seeded Editor has the Editor role but not the flag the admin checks.
editor.update!(is_editor: true, accepted_terms: true)

draft = lambda do |title, **attributes|
  Document.create!(
    title: title,
    summary: 'An invented document for testing.',
    published: false,
    document_type: DocumentType.find_by!(name: 'Historical Primary Sources'),
    language: Language.first,
    reference_type: ReferenceType.first,
    user: editor,
    contributors: [editor],
    topics: [Topic.first],
    **attributes
  )
end

# Eleven documents and the scan make two pages in the unpublished table.
(1..11).each do |n|
  draft.call(format('Example Unpublished %02d', n), document_style: 'noscan',
             body: Body.new(text: '<p>Example text.</p>'))
end

# Saving a PDF queues the worker that turns its pages into images. Run the
# job here instead, so the setup needs no Redis.
scan = Sidekiq::Testing.inline! do
  draft.call('Example Scan With Pages', document_style: 'scan',
             pdf: File.open(Rails.root.join('spec', 'fixtures', 'files', 'three-pages.pdf')))
end
raise "The scan has #{scan.pages.count} pages, not 3" unless scan.pages.count == 3

# A project page with a named filter. The seeds leave the description
# nil, which the page cannot show; the admin form saves one. Project 3,
# so that the filter's id (1 on a fresh dataset) is not the project's.
# Saved without validation: see spec/models/named_filter_spec.rb.
project = Project.find_by!(name: 'Example Project 3')
project.update!(description: '<p>An invented project.</p>')
NamedFilter.new(name: 'Example Filter', q: 'Example', project: project).save!(validate: false)

# A contributor with more documents than a page of results holds, so that
# the contributor's page and the search page each show Load More.
paged = User.create!(
  email: 'paged@example.org', password: 'testpassword', first_name: 'Paged', last_name: 'Contributor',
  role: Role.find_by!(title: 'Contributor'), collaborator: Collaborator.first
)
(1..21).each do |n|
  Document.create!(
    title: format('Paged Document %02d', n),
    summary: 'An invented document for testing.',
    published: true,
    document_style: 'noscan',
    document_type: DocumentType.find_by!(name: 'Historical Primary Sources'),
    language: Language.first,
    reference_type: ReferenceType.first,
    user: paged,
    contributors: [paged]
  )
end

Sunspot.commit
