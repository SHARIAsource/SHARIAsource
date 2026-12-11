module TopicsHelper
  # The data CreateViz in topicThemeViz.js draws for the topics page: a
  # circle for each topic or theme, and in it a circle for each document
  # type that has documents. field is :topic or :theme.
  def topic_chart_data(table, field)
    {
      name: field.to_s.pluralize,
      children: table[field.to_s.pluralize.to_sym].each_with_index.map do |record, row|
        {
          name: record.name,
          searchLink: search_path(field => [record.id], q: ''),
          children: table[:document_types].each_with_index.filter_map do |document_type, column|
            count = table[:counts][row][column]
            next unless count > 0

            {
              name: document_type.name,
              size: count,
              searchLink: search_path(field => [record.id], document_type: document_type.self_and_descendant_ids, q: '')
            }
          end
        }
      end
    }
  end
end
