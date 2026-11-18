class ReviewPolicy < ApplicationPolicy
  def index?
    true
  end

  def show?
    true
  end

  def create?
    user_account? && record.order&.user_id == user.id &&
      (record.reviewable_id == record.order.restaurant_id ||
        record.order.order_items.exists?(menu_item_id: record.reviewable_id))
  end

  def update?
    owns?(record, :user)
  end

  def destroy?
    platform_admin? || owns?(record, :user) || selected_organization_admin_for?(record.order&.restaurant&.organization)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.is_a?(AdminAccount) || user.nil?
      return scope.where(user_id: user.id) if user.is_a?(User) && !user.organization_admin?
      if user.is_a?(User)
        organization_id = user.administered_organizations.where(id: Current.organization&.id).select(:id)
        order_ids = Order.joins(:restaurant).where(restaurants: { organization_id: organization_id }).select(:id)
        return scope.where(order_id: order_ids)
      end

      scope.none
    end
  end
end
