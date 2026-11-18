class StaffWorkspacePolicy < ApplicationPolicy
  def access?
    user_account? && (user.staff? || organization_admin_for?(Current.organization)) &&
      (Current.restaurant.nil? || staff_for?(Current.restaurant))
  end
end
