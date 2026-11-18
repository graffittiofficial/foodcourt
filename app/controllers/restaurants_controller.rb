class RestaurantsController < ApplicationController
  allow_unauthenticated_access

  def index
    @query = params[:q].to_s.strip
    @restaurants = policy_scope(Restaurant).includes(:reviews, :photo_attachment, menu_items: [ :photo_attachment ]).order(:name)
    @restaurants = Search::Filter.restaurants(@restaurants, @query)
  end

  def show
    @restaurant = policy_scope(Restaurant).includes(:reviews, :photo_attachment, menu_items: [ :reviews, :photo_attachment ]).find(params[:id])
    authorize @restaurant, :show?
    @menu_items = @restaurant.menu_items.available.includes(:reviews, :photo_attachment).order(:name)
  end
end
