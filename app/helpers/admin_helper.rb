module AdminHelper
  def admin_title(page_title)
    [page_title, 'SHARIAsource Admin'].flatten.reject(&:empty?).join ' | '
  end

  # The token that files uploaded on a new record's form carry until the
  # record is saved and claims them. The form sends it back, so the form
  # shown again after a failed save keeps it, if it has the shape made
  # here: the page shows it in a field and a script. One per request,
  # because the document form has two upload boxes.
  def attached_file_token
    @attached_file_token ||= AttachedFile.token_from(params[:attached_file_token]) || SecureRandom.urlsafe_base64(24)
  end
end
