class MiscController < ApplicationController
  def show
    begin
      @misc = Misc.find_by_slug!(params[:slug])
    rescue ActiveRecord::RecordNotFound
      respond_to do |format|
        format.html { render plain: "That Misc. Page doesn't exist or has moved. Check Misc. Pages", status: :not_found }
        # Plain text whatever the format: forgery protection refuses to send
        # JavaScript, even an empty 404, in answer to a cross-origin GET.
        format.any { head :not_found, content_type: 'text/plain' }
      end
    end
  end
end
