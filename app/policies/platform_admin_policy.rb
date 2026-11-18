class PlatformAdminPolicy < ApplicationPolicy
  def access?
    platform_admin?
  end
end
