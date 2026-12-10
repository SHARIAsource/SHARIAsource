class RegistrationsController < Devise::RegistrationsController
  layout 'admin'

  private

  def account_update_params
    params.require(:user).permit(:email, :password, :password_confirmation,
                                 :current_password, :accepted_terms)
  end
end
