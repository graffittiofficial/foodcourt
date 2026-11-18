class AdminAccountPolicy < ApplicationPolicy
  def create?
    false
  end

  def index?
    platform_admin?
  end
end
