class OrdersController < ApplicationController
  before_action :authorize_customer_order, only: :show

  def authorize_customer_order
    unless Current.account.is_a?(User) && Current.user.customer?
      skip_authorization
      return
    end

    authorize policy_scope(Order).find(params[:id]), :show?
  end
  before_action :require_customer
  before_action :set_order, only: :show

  def index
    @query = params[:q].to_s.strip
    @orders = Search::Filter.orders(
      policy_scope(Order).includes(
        :order_items,
        { restaurant: :photo_attachment },
        checkout_group: :restaurant
      ),
      @query,
      include_driver: false
    ).order(created_at: :desc)
  end

  def show
    @restaurant_review = @order.reviews.find { |review| review.reviewable_type == "Restaurant" }
    @menu_item_reviews = @order.reviews.select { |review| review.reviewable_type == "MenuItem" }.index_by(&:reviewable_id)
  end

  private

  def require_customer
    return if Current.account.is_a?(User) && Current.account.customer?

    redirect_to root_path, alert: "Customer access is required."
  end

  def set_order
    @order = Current.account.orders.includes(
      :reviews,
      { restaurant: :photo_attachment },
      { order_items: [ menu_item: :photo_attachment ] },
      checkout_group: :checkout
    ).find(params[:id])
  end
end
