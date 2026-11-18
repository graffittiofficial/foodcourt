class MenuItemPolicy < ApplicationPolicy
  def index?
    true
  end

  def show?
    true
  end

  def create?
    platform_admin? || staff_for?(record.restaurant)
  end

  def update?
    platform_admin? || staff_for?(record.restaurant)
  end

  def destroy?
    update?
  end

  def archive?
    update?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.is_a?(AdminAccount) || user.nil?
      return scope.where(restaurant_id: user.restaurants.select(:id)) if user.is_a?(User) && user.staff?
      return scope.where(restaurant_id: user.administered_organizations
        .where(id: Current.organization&.id).joins(:restaurants).select("restaurants.id")) if user.is_a?(User) && user.organization_admin?

      scope.all
    end
  end
end
