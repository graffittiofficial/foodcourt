class OrganizationPolicy < ApplicationPolicy
  def index?
    platform_admin? || user_account?
  end

  def show?
    platform_admin? || selected_organization_admin_for?(record)
  end

  def manage?
    selected_organization_admin_for?(record)
  end

  def create?
    platform_admin?
  end

  def update?
    platform_admin? || organization_admin_for?(record)
  end

  def destroy?
    platform_admin?
  end

  def switch?
    organization_admin_for?(record)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.is_a?(AdminAccount)
      return scope.where(id: user.administered_organizations.select(:id)) if user.is_a?(User)

      scope.none
    end
  end
end
