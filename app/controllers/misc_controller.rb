class MiscController < ApplicationController
  def show
    begin
      @misc = Misc.find_by_slug!(params[:slug])
    rescue ActiveRecord::RecordNotFound
      respond_to do |format|
        format.html { render plain: "That Misc. Page doesn't exist or has moved. Check Misc. Pages", status: :not_found }
        format.any { head :not_found }
      end
    end
  end
end
