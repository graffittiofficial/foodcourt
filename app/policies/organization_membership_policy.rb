class OrganizationMembershipPolicy < ApplicationPolicy
  def index?
    platform_admin? || selected_organization_admin_for?(Current.organization)
  end

  def destroy?
    platform_admin? || selected_organization_admin_for?(record.organization)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.is_a?(AdminAccount)
      return scope.where(organization_id: Reports::Access.organizations_for(user)
        .where(id: Current.organization&.id).select(:id)) if user.is_a?(User)

      scope.none
    end
  end
end
