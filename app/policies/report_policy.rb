class ReportPolicy < ApplicationPolicy
  def index?
    user_account?
  end

  def show?
    record.accessible_by?(user)
  end

  def download?
    show?
  end

  def create?
    Reports::Access.can_access_scope?(
      user,
      organization: record.organization,
      restaurant: record.restaurant
    )
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.is_a?(User)

      scope.where(organization_id: Reports::Access.organizations_for(user).select(:id), restaurant_id: nil)
        .or(scope.where(restaurant_id: Reports::Access.restaurants_for(user).select(:id)))
    end
  end
end
