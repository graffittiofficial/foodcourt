module Admin
  class BaseController < ApplicationController
    before_action :authorize_platform_access

    private

    def authorize_platform_access
      authorize :platform_admin, :access?
      collection = {
        "organizations" => Organization,
        "restaurants" => Restaurant,
        "drivers" => User,
        "orders" => Order,
        "order_history" => Order,
        "reviews" => Review
      }[controller_name]
      policy_scope(collection) if action_name == "index" && collection

      case [ controller_name, action_name ]
      when [ "dashboard", "show" ]
        authorize :admin_dashboard, :show?
      when [ "organizations", "create" ]
        authorize Organization, :create?
      when [ "organizations", "destroy" ]
        authorize scoped_record(Organization), :destroy?
      when [ "restaurants", "new" ], [ "restaurants", "create" ]
        authorize Restaurant, :create?
      when [ "restaurants", "edit" ], [ "restaurants", "update" ]
        authorize scoped_record(Restaurant), action_name == "edit" ? :edit? : :update?
      when [ "restaurants", "connect" ]
        authorize scoped_record(Restaurant), :connect?
      when [ "drivers", "new" ], [ "drivers", "create" ]
        authorize User, :create?
      when [ "invitations", "resend" ], [ "invitations", "destroy" ]
        invitation = policy_scope(Invitation).find(params[:id])
        authorize invitation, action_name == "resend" ? :resend? : :destroy?
      when [ "orders", "update" ]
        authorize scoped_record(Order), :update?
      when [ "reviews", "destroy" ]
        authorize scoped_record(Review), :destroy?
      when [ "menu_items", "edit" ], [ "menu_items", "update" ]
        restaurant = policy_scope(Restaurant).find(params[:restaurant_id])
        authorize restaurant, :update?
        item = policy_scope(MenuItem).where(restaurant_id: restaurant.id).find(params[:id])
        authorize item, action_name == "edit" ? :edit? : :update?
      end
    end

    def scoped_record(model)
      policy_scope(model).find(params[:id])
    end
    layout "admin"

    before_action :require_admin

    private

    def require_admin
      return if Current.account&.admin?

      redirect_to new_session_path, alert: "Admin access is required."
    end
  end
end
