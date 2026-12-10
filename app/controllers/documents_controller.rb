class DocumentsController < ApplicationController
  def show
    document = Document.find params[:id]
    if document.viewable_by?(current_user)
      PopularityWorker.perform_async(document.id, 'increment!')
      PopularityWorker.perform_in(3.months, document.id, 'decrement!')
    else
      send_to_login
    end
    @document = DocumentPresenter.new document
  end

  def index
    @documents = Document.published.limit(20)
    respond_to do |format|
      format.rss { render layout: false }
    end
  end

  def download
    document = Document.find params[:document_id]
    return send_to_login unless document.viewable_by?(current_user)
    # The page keeps a protected document's text behind its password, and
    # the PDF holds the same text.
    return head :forbidden if document.use_content_password?
    return head :not_found if document.pdf.blank?

    send_file document.pdf.path
  end

  def secure_content
    @document = Document.find params[:document_id]

    form = params[:password]
    password = form[:content_password] if form.is_a?(ActionController::Parameters)
    correct_password = @document.viewable_by?(current_user) &&
                       @document.authenticate_content_password(password)

    respond_to do |format|
      if correct_password
        @show_secure_content = true
        if @document.pages.present?
          partial = 'scan_viewer'
        else
          partial = 'body_text'
        end
        format.html { render partial: partial, layout: false }
      else
        # The password form shows "Password incorrect" for any error status.
        format.html { head :forbidden }
      end
    end
  end

  private

  def send_to_login
    # TODO: Display a less hostile warning message
    flash[:notice] = "You must be signed in and authorized to see this document"
    redirect_to '/users/login'
  end
end
