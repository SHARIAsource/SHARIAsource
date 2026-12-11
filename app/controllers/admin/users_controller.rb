class Admin::UsersController < AdminController
  before_action :ensure_elevated!
  before_action :fetch_user, only: [:edit, :update, :destroy]
  before_action :fetch_author, only: [:update, :create]

  def index
    if current_user.is_admin
      @users = User.all.order(:last_name_without_articles)
    else
      # The accounts under this user that they may edit: see User#can_edit?.
      @users = current_user.descendants.where(is_admin: [false, nil]).order(:last_name_without_articles)
    end
  end

  def new
    # The Supervisor box starts on the user who makes the account.
    @user = User.new parent: current_user
  end

  def edit
  end

  def create
    random_pass = SecureRandom.urlsafe_base64(24)
    @user = User.new permitted_params
    @user.password = @user.password_confirmation = random_pass
    @user.attached_files = uploaded_attached_files
    if within_rights? && @user.save
      @user.update_author(@author)
      flash[:notice] = 'Account created successfully'
      @user.send_reset_password_instructions
      redirect_to admin_users_path
    else
      flash.now[:error] = @user.errors.full_messages.to_sentence
      render :new
    end
  end

  def update
    # Only the form sends the Author box, and saving it blank unlinks the
    # author. The Reset Password button sends no author.
    author_sent = params[:user].key?(:author_id)
    @user.assign_attributes permitted_params
    if within_rights? && @user.save && (!author_sent || @user.update_author(@author))
      # The Reset Password button sends this alone. The mail goes out
      # only with a save that went through.
      @user.send_reset_password_instructions if params[:user][:force_password_reset]
      flash[:notice] = 'Account updated successfully'
      redirect_to admin_users_path
    else
      flash.now[:error] = @user.errors.full_messages.to_sentence
      render :edit
    end
  end

  def destroy
    if @user.destroy
      redirect_to admin_users_path, flash: {
        notice: 'Account deleted successfully'
      }
    else
      redirect_to admin_users_path, flash: {
        alert: @user.errors.full_messages.to_sentence
      }
    end
  end

  protected

  def permitted_params
    params.require(:user).permit(:is_editor, :requires_approval, :first_name,
                                 :last_name, :about, :avatar, :email,
                                 :collaborator_id, :parent_id, :disabled,
                                 :is_admin, :is_senior_scholar, :is_password_protector,
                                 :is_original_author,
                                 :role_id, :term_start_year, :term_end_year)
  end

  # Only an admin gives or takes the admin role. Any other user places an
  # account under themselves or under an account in their own tree. When
  # @user breaks either rule, it gets the reason as an error.
  def within_rights?
    return true if current_user.is_admin?

    reason =
      if @user.is_admin? != @user.is_admin_was.present?
        'Only an admin can change the Admin box'
      elsif !current_user.self_and_descendant_ids.include?(@user.parent_id)
        'The supervisor must be you or an account under you'
      end
    @user.errors.add(:base, reason) if reason
    !reason
  end

  def fetch_author
    author_id = params[:user].fetch(:author_id, nil)

    if author_id.present?
      @author = Author.find(author_id)
    else
      @author = nil
    end

    # Linking an author takes it from the account that has it, so that
    # account must be one the current user may edit.
    owner = @author&.user
    return if owner.nil? || current_user.can_edit?(owner)

    # The form again, with what was typed and the reason. A new account
    # keeps the files uploaded on its form, as create gives them to it.
    @user ||= User.new attached_files: uploaded_attached_files
    @user.assign_attributes permitted_params
    flash.now[:error] = 'That author is linked to an account you may not edit. ' \
                        'Choose another author, or ask an admin to move it.'
    render @user.new_record? ? :new : :edit
  end

  def fetch_user
    @user = User.find params[:id]
    redirect_to admin_users_path unless current_user.can_edit?(@user)
  end
end
