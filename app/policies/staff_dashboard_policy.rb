class StaffDashboardPolicy < ApplicationPolicy
  def show?
    staff_for?(Current.restaurant)
  end
end
