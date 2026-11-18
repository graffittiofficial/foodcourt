class AdminDashboardPolicy < ApplicationPolicy
  def show?
    platform_admin?
  end
end
