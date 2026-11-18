class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    @user = user
    @record = record
  end

  def index?
    false
  end

  def show?
    false
  end

  def create?
    false
  end

  def new?
    create?
  end

  def update?
    false
  end

  def edit?
    update?
  end

  def destroy?
    false
  end

  class Scope
    attr_reader :user, :scope

    def initialize(user, scope)
      @user = user
      @scope = scope
    end

    def resolve
      scope.none
    end
  end

  private

  def platform_admin?
    user.is_a?(AdminAccount)
  end

  def user_account?
    user.is_a?(User)
  end

  def organization_admin_for?(organization)
    user_account? && organization.present? && user.organization_admin_for?(organization)
  end

  def staff_for?(restaurant)
    user_account? && restaurant.present? &&
      (user.staff_for?(restaurant) || selected_organization_admin_for?(restaurant.organization))
  end

  def selected_organization_admin_for?(organization)
    organization_admin_for?(organization) && Current.organization&.id == organization.id
  end

  def owns?(record, association)
    user_account? && record.public_send(association)&.id == user.id
  end
end
