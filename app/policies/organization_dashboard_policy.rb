class OrganizationDashboardPolicy < ApplicationPolicy
  def show?
    organization_admin_for?(Current.organization)
  end
end
