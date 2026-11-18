class InvitationPolicy < ApplicationPolicy
  def index?
    platform_admin? || user_account?
  end

  def show?
    true
  end

  def accept?
    true
  end

  def create?
    platform_admin? || selected_organization_admin_for?(record.organization)
  end

  def resend?
    manageable? && record.accepted_at.nil? && record.revoked_at.nil?
  end

  def destroy?
    manageable?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.is_a?(AdminAccount)
      return scope.where(organization_id: Reports::Access.organizations_for(user)
        .where(id: Current.organization&.id).select(:id)) if user.is_a?(User)

      scope.none
    end
  end

  private

  def manageable?
    platform_admin? && record.invited_by_admin_id == user.id ||
      user_account? && selected_organization_admin_for?(record.organization)
  end
end
