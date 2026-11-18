module Staff
  class BaseController < ApplicationController
    private

    def authorize_staff_workspace
      authorize :staff_workspace, :access?
      authorize Current.restaurant, :update? if Current.restaurant
      collection = {
        "restaurants" => Restaurant,
        "orders" => Order,
        "menu_items" => MenuItem
      }[controller_name]
      policy_scope(collection) if action_name == "index" && collection

      case [ controller_name, action_name ]
      when [ "restaurants", "select" ]
        authorize policy_scope(Restaurant).find(params[:id]), :update?
      when [ "orders", "new" ], [ "orders", "create" ]
        authorize Order.new(restaurant: Current.restaurant), :create?
      when [ "orders", "show" ], [ "orders", "advance" ], [ "orders", "cancel" ]
        authorize policy_scope(Order).find(params[:id]), "#{action_name}?"
      when [ "menu_items", "new" ], [ "menu_items", "create" ]
        authorize MenuItem.new(restaurant: Current.restaurant), :create?
      when [ "menu_items", "edit" ], [ "menu_items", "update" ], [ "menu_items", "archive" ]
        item = policy_scope(MenuItem).where(restaurant_id: Current.restaurant.id).find(params[:id])
        authorize item, action_name == "archive" ? :archive? : action_name == "edit" ? :edit? : :update?
      end
    end
    before_action :require_staff
    before_action :set_current_organization
    before_action :set_current_restaurant
    before_action :authorize_staff_workspace

    private

    def require_staff
      return if Current.user.is_a?(User) && (Current.user.staff? || Current.user.organization_admin?)

      head :forbidden
    end

    def current_restaurant
      Current.restaurant
    end

    def set_current_restaurant
      restaurants = available_restaurants
      Current.restaurant = restaurants.find_by(id: session[:staff_restaurant_id])
      return if Current.restaurant

      session.delete(:staff_restaurant_id)
      redirect_to staff_restaurants_path
    end

    def set_current_organization
      return unless Current.user.organization_admin?

      Current.organization = Current.user.administered_organizations.find_by(id: session[:organization_id])
      return if Current.organization

      session.delete(:organization_id)
      session.delete(:staff_restaurant_id)
      redirect_to organizations_path
    end

    def available_restaurants
      return Current.user.restaurants unless Current.organization

      Restaurant.where(organization_id: Current.organization.id)
    end
  end
end
