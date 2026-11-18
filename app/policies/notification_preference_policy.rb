class NotificationPreferencePolicy < ApplicationPolicy
  def show?
    recipient_account?
  end

  def update?
    recipient_account?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.is_a?(User) || user.is_a?(AdminAccount)

      scope.where(account: user)
    end
  end

  private

  def recipient_account?
    user.is_a?(User) || user.is_a?(AdminAccount)
  end
end
