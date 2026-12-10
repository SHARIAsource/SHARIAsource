class Admin::UsersController < AdminController
  before_action :ensure_elevated!
  before_action :fetch_user, only: [:edit, :update, :destroy]
  before_action :fetch_author, only: [:update, :create]

  def index
    if current_user.is_admin
      @users = User.all.order(:last_name_without_articles)
    else
      @users = current_user.descendants.order(:last_name_without_articles)
    end
  end

  def new
    @user = User.new
  end

  def edit
  end

  def create
    random_pass = SecureRandom.urlsafe_base64(24)
    @user = User.new permitted_params
    @user.password = @user.password_confirmation = random_pass
    @user.attached_files = uploaded_attached_files
    if @user.save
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
    if params[:user][:force_password_reset]
      @user.send_reset_password_instructions
    end
    # Only the form sends the Author box, and saving it blank unlinks the
    # author. The Reset Password button sends no author.
    author_sent = params[:user].key?(:author_id)
    if @user.update(permitted_params) && (!author_sent || @user.update_author(@author))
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

    # The form again, with what was typed and the reason.
    @user ||= User.new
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
