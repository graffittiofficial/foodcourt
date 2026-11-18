class HomeController < ApplicationController
  before_action :resume_session
  allow_unauthenticated_access

  def show
    restaurants = policy_scope(Restaurant)

    if Current.account&.admin?
      redirect_to admin_root_path
    elsif Current.account.is_a?(User) && Current.user.organization_admin?
      redirect_to organizations_path
    elsif Current.account&.staff?
      redirect_to staff_dashboard_path
    elsif Current.account&.driver?
      redirect_to driver_root_path
    else
      @query = params[:q].to_s.strip
      @restaurants = restaurants.includes(:reviews, :photo_attachment, menu_items: [ :photo_attachment ]).order(:name)
      @restaurants = Search::Filter.restaurants(@restaurants, @query)
    end
  end
end
