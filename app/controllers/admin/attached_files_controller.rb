class Admin::AttachedFilesController < AdminController

  # TODO: Change this to verify they are contributors and logged in
  before_action :ensure_editor!
  before_action :set_attachable, only: [:create]

  def create
    file_params = {
      token: upload_token,
      file: params[:file],
      user: current_user,
    }
    attached_file = AttachedFile.new(file_params)
    # The upload box shows this text to the user.
    unless attached_file.save
      return render plain: attached_file.errors.full_messages.to_sentence, status: :unprocessable_entity
    end
    @attachable.attached_files << attached_file

    render partial: 'admin/shared/attached_files_list', locals: {attachable: @attachable}
  end

  protected

  def set_attachable
    attachable_type = params[:type]
    id = params[:id]

    if attachable_type && !AttachedFile.registered_attachable?(attachable_type)
      raise "Unregistered attachable_type: '#{attachable_type}' You'll need to register that class name in AttachedFile."
    end

    if id && attachable_type
      @attachable = AttachedFile.find_attachable(id: id, type: attachable_type)
      # Every Editor may edit a document, a collaborator and a page. An
      # account has a narrower rule, the one its form in the admin has.
      if @attachable.is_a?(User) && !current_user.can_edit?(@attachable)
        # The upload box shows the text of a 422.
        render plain: 'You may not attach files to this account.', status: :unprocessable_entity
      end
    elsif upload_token
      @attachable = attachable_type.constantize.new
      # The files the record will claim when it is saved.
      @attachable.attached_files << AttachedFile.where(token: upload_token, user: current_user)
    else
      raise "Token or type required to find attachable object"
    end
  end

  # The form's token, if it has the shape the forms make.
  def upload_token
    AttachedFile.token_from(params[:token])
  end

  def permitted_params
    params.require(:document_type).permit(:name, :parent_id, :sort_order)
  end

end
