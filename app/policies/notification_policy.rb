class NotificationPolicy < ApplicationPolicy
  def index?
    recipient_account?
  end

  def mark_read?
    recipient_account? && record.recipient == user
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.is_a?(User) || user.is_a?(AdminAccount)

      scope.where(recipient: user)
    end
  end

  private

  def recipient_account?
    user.is_a?(User) || user.is_a?(AdminAccount)
  end
end
