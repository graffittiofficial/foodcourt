class RestaurantPolicy < ApplicationPolicy
  def index?
    true
  end

  def show?
    true
  end

  def create?
    platform_admin? || (user_account? && selected_organization_admin_for?(Current.organization))
  end

  def update?
    platform_admin? || staff_for?(record)
  end

  def edit?
    update?
  end

  def connect?
    platform_admin?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.is_a?(AdminAccount) || user.nil?
      return scope.where(id: user.administered_organizations.find_by(id: Current.organization&.id)&.restaurants&.select(:id)) if user.organization_admin?
      return scope.where(id: user.restaurants.select(:id)) if user.staff?
      return scope.joins(:orders).where(orders: { driver_id: user.id }).distinct if user.driver?

      scope.all
    end
  end
end
