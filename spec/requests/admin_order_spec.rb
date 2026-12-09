require 'rails_helper'

# The order of the admin's ordered lists. Each row has move up and move
# down links. Most lists also have a link that sorts them by name, and
# some a link that sorts them by date. jquery_ujs sends each link as a
# PUT with the link's data-params as its fields; these examples read the
# links from the index page and send them the same way.
RSpec.describe 'Admin list order', type: :request do
  include_context 'fake dataset'

  before(:context) do
    # The seeds have no tags.
    3.times { |n| Tag.create!(name: "Example Tag #{n + 1}") }
  end

  before { sign_in User.find_by!(email: 'editor@example.org') }

  def click(path, text, href = nil)
    get path
    link = Nokogiri::HTML(response.body).css('a').find { |a| a.text == text && (href.nil? || a['href'] == href) }
    raise "#{path} has no #{text} link#{" to #{href}" if href}" unless link

    put link['href'], params: JSON.parse(link['data-params'] || '{}'), xhr: true
  end

  # The ids of the rows a move or a sort reorders, in the given order.
  def listed(rows, column = :sort_order)
    rows.reorder(column).pluck(:id)
  end

  # Moves the last row to the top, so that a sort has something to do.
  def expect_shuffled(rows, column)
    rows.reorder(:sort_order).last.update!(sort_order_position: :first)
    expect(listed(rows)).not_to eq listed(rows, column)
  end

  {
    # path => [model, the link that sorts by name, the link that sorts by date]
    'collaborators' => [Collaborator, nil, nil],
    'topics' => [Topic, 'Name', 'Created At'],
    'themes' => [Theme, 'Name', 'Created At'],
    'tags' => [Tag, 'Name', 'Created At'],
    'reference-types' => [ReferenceType, 'Name', 'Created At'],
    'languages' => [Language, 'Name', nil],
    'document-types' => [DocumentType, 'Sort all by name', nil],
    'regions' => [Region, 'Sort all by name', nil],
    'eras' => [Era, 'Sort all by name', nil]
  }.each do |path, (model, by_name, by_date)|
    describe "/admin/#{path}" do
      # A tree moves and sorts its top level here.
      let(:rows) { model.column_names.include?('parent_id') ? model.where(parent_id: nil) : model.all }

      # These two controllers look the row up by params[:tag_id], but the
      # route names the parameter topic_id or theme_id.
      let(:move_fault) do
        "Admin::#{model.name.pluralize}Controller#sort reads params[:tag_id]" if [Topic, Theme].include?(model)
      end

      it 'moves a row up' do
        pending(move_fault) if move_fault
        first, second, *rest = listed(rows)
        click "/admin/#{path}", '▲', "/admin/#{path}/#{second}/sort"
        expect(response).to have_http_status(:ok)
        expect(listed(rows)).to eq [second, first, *rest]
      end

      it 'moves a row down' do
        pending(move_fault) if move_fault
        first, second, *rest = listed(rows)
        click "/admin/#{path}", '▼', "/admin/#{path}/#{first}/sort"
        expect(response).to have_http_status(:ok)
        expect(listed(rows)).to eq [second, first, *rest]
      end

      if by_name
        it 'sorts the list by name' do
          if by_name == 'Name'
            pending('the Name heading links to /admin/<list>/<model>/sort, not to the sort_name route')
          end
          expect_shuffled rows, :name
          click "/admin/#{path}", by_name
          expect(response).to have_http_status(:ok)
          expect(listed(rows)).to eq listed(rows, :name)
        end
      end

      if by_date
        it 'sorts the list by date' do
          expect_shuffled rows, :created_at
          click "/admin/#{path}", by_date
          expect(response).to have_http_status(:ok)
          expect(listed(rows)).to eq listed(rows, :created_at)
        end
      end
    end
  end
end
