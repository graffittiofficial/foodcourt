class UserPolicy < ApplicationPolicy
  def index?
    platform_admin?
  end

  def create?
    platform_admin?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      user.is_a?(AdminAccount) ? scope.all : scope.none
    end
  end
end
