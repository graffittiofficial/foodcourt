module OrganizationAdmin
  class BaseController < ApplicationController
    CHART_DATE_RANGES = { "7" => 7, "30" => 30, "90" => 90 }.freeze

    layout "organization_admin"

    before_action :require_organization_admin
    before_action :set_current_organization
    before_action :authorize_current_organization
    helper_method :current_organization

    private

    def authorize_current_organization
      authorize Current.organization, :manage?
      collection = {
        "restaurants" => Restaurant,
        "order_history" => Order,
        "reviews" => Review,
        "admins" => OrganizationMembership,
        "staff" => RestaurantMembership
      }[controller_name]
      policy_scope(collection) if action_name == "index" && collection

      case [ controller_name, action_name ]
      when [ "dashboard", "show" ]
        authorize :organization_dashboard, :show?
      when [ "profile", "edit" ], [ "profile", "update" ]
        authorize Current.organization, action_name == "edit" ? :edit? : :update?
      when [ "restaurants", "new" ], [ "restaurants", "create" ]
        authorize Restaurant.new(organization: Current.organization), :create?
      when [ "restaurants", "edit" ], [ "restaurants", "update" ]
        restaurant = policy_scope(Restaurant).find(params[:id])
        authorize restaurant, action_name == "edit" ? :edit? : :update?
      when [ "admins", "create" ]
        authorize Invitation.new(organization: Current.organization), :create?
      when [ "admins", "destroy" ]
        authorize policy_scope(OrganizationMembership).find(params[:id]), :destroy?
      when [ "staff", "create" ]
        authorize Invitation.new(organization: Current.organization), :create?
      when [ "staff", "destroy" ]
        authorize policy_scope(RestaurantMembership).find(params[:id]), :destroy?
      when [ "invitations", "resend" ], [ "invitations", "destroy" ]
        invitation = policy_scope(Invitation).find(params[:id])
        authorize invitation, action_name == "resend" ? :resend? : :destroy?
      end
    end

    def require_organization_admin
      return if Current.user.is_a?(User) && Current.user.organization_admin?

      head :forbidden
    end

    def set_current_organization
      @current_organization = Current.user.administered_organizations.find_by(id: session[:organization_id])
      return Current.organization = @current_organization if @current_organization

      session.delete(:organization_id)
      redirect_to organizations_path
    end

    def current_organization
      Current.organization
    end

    def invite_user(role:, email_address:, restaurants: [])
      invitation = current_organization.invitations.new(
        role: role,
        email_address: email_address,
        invited_by_user: Current.user
      )
      restaurants.each { |restaurant| invitation.invitation_restaurants.build(restaurant: restaurant) }
      if invitation.save
        InvitationsMailer.invite(invitation, invitation.token).deliver_later
        invitation
      else
        invitation
      end
    end
  end
end
