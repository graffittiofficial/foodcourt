class CheckoutPolicy < ApplicationPolicy
  def create?
    user.nil? || user_account? && user.customer?
  end

  def show?
    return user_account? && user.customer? unless record.is_a?(Checkout)

    owns?(record, :user)
  end

  def success?
    show?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.where(user_id: user.id) if user.is_a?(User)

      scope.none
    end
  end
end
