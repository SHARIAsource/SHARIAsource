xml.instruct! :xml, version: '1.0'
xml.rss version: '2.0' do
  xml.channel do
    xml.title 'SHARIASource'
    xml.description 'The online portal for academic content and context on Islamic law'
    xml.link root_url

    for document in @documents
      xml.item do
        xml.title document.title
        if document.document_style == 'scan' && document.pages.present?
          images = []
          document.pages.each do |page|
            thumb = page.image.thumb.url
            next unless thumb
            url = URI(root_url)
            url.path = thumb
            images.push image_tag(url.to_s)
          end
          xml.description images.any? ? images.join('') : 'No content provided.'
        elsif document.body && document.body.text.present?
          xml.description document.body.text
        else
          xml.description 'No content provided.'
        end
        xml.pubDate document.created_at.to_formatted_s(:rfc822)
        xml.link document_url(document)
        xml.guid document_url(document)
      end
    end
  end
end
