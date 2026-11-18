class DriverWorkspacePolicy < ApplicationPolicy
  def access?
    user_account? && user.driver?
  end
end
