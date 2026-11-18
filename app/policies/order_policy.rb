class OrderPolicy < ApplicationPolicy
  def index?
    platform_admin? || user_account?
  end

  def show?
    platform_admin? || owns?(record, :user) || staff_for?(record.restaurant) ||
      user_account? && user.driver? && record.driver_id == user.id
  end

  def create?
    platform_admin? || staff_for?(record.restaurant)
  end

  def update?
    platform_admin? || staff_for?(record.restaurant)
  end

  def advance?
    staff_for?(record.restaurant) ||
      user_account? && user.driver? && record.driver_id == user.id
  end

  def cancel?
    staff_for?(record.restaurant)
  end

  def review?
    user_account? && record.user_id == user.id
  end

  def assign?
    platform_admin?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.is_a?(AdminAccount)
      return scope.none unless user.is_a?(User)

      result = scope.where(user_id: user.id)
      result = result.or(scope.where(restaurant_id: user.restaurants.select(:id))) if user.staff?
      if user.organization_admin?
        organization_id = user.administered_organizations.where(id: Current.organization&.id).select(:id)
        restaurant_ids = Restaurant.where(organization_id: organization_id).select(:id)
        result = result.or(scope.where(restaurant_id: restaurant_ids))
      end
      result = result.or(scope.where(driver_id: user.id)) if user.driver?
      result
    end
  end
end
