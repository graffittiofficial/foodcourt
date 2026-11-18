require "test_helper"

class PoliciesTest < ActiveSupport::TestCase
  setup do
    @organization = create_organization(name: "Policy Organization")
    @restaurant = create_restaurant(name: "Policy Restaurant", organization: @organization)
    @outside_organization = create_organization(name: "Outside Policy Organization")
    @outside_restaurant = create_restaurant(name: "Outside Policy Restaurant", organization: @outside_organization)
    @admin = AdminAccount.create!(email_address: "policy-admin@example.test", password: "password")
    @organization_admin = create_user("policy-org@example.test")
    OrganizationMembership.create!(organization: @organization, user: @organization_admin)
    OrganizationMembership.create!(organization: @outside_organization, user: @organization_admin)
    @staff = create_user("policy-staff@example.test")
    RestaurantMembership.create!(restaurant: @restaurant, user: @staff)
    @customer = create_user("policy-customer@example.test")
    @driver = create_user("policy-driver@example.test", role: :driver, name: "Policy Driver")
    @order = Order.create!(
      restaurant: @restaurant,
      user: @customer,
      customer_name: "Policy Customer",
      status: :completed,
      delivery_status: :delivered
    )
    @driver_order = Order.create!(
      restaurant: @restaurant,
      driver: @driver,
      customer_name: "Driver Customer",
      delivery_status: :assigned
    )
    @menu_item = MenuItem.create!(restaurant: @restaurant, name: "Policy Item", price: "5.00")
    @order.order_items.create!(menu_item: @menu_item, quantity: 1, unit_price: "5.00")
    @review = Review.create!(
      user: @customer,
      order: @order,
      reviewable: @restaurant,
      rating: 5,
      body: "Good"
    )
  end

  teardown do
    Current.reset
  end

  test "default application policy denies access and returns an empty scope" do
    policy = ApplicationPolicy.new(nil, Object.new)

    assert_not policy.index?
    assert_not policy.show?
    assert_not policy.create?
    assert_not policy.update?
    assert_not policy.destroy?
    assert_empty ApplicationPolicy::Scope.new(nil, Restaurant.all).resolve
  end

  test "organization policies and scopes distinguish platform admins and organization members" do
    Current.organization = @organization
    policy = OrganizationPolicy.new(@organization_admin, @organization)
    assert policy.index?
    assert policy.show?
    assert policy.manage?
    assert policy.switch?
    assert_not policy.create?
    assert_not policy.destroy?
    assert_equal [ @organization, @outside_organization ].sort_by(&:id),
      OrganizationPolicy::Scope.new(@organization_admin, Organization.all).resolve.order(:id).to_a
    assert_equal Organization.all.order(:id).to_a,
      OrganizationPolicy::Scope.new(@admin, Organization.all).resolve.order(:id).to_a
    assert_empty OrganizationPolicy::Scope.new(nil, Organization.all).resolve
    assert OrganizationPolicy.new(@admin, @organization).create?
    assert OrganizationPolicy.new(@admin, @organization).destroy?
    assert_not OrganizationPolicy.new(@staff, @organization).manage?
  end

  test "restaurant and menu item scopes follow the current organization and staff memberships" do
    Current.organization = @organization
    org_restaurants = RestaurantPolicy::Scope.new(@organization_admin, Restaurant.all).resolve
    assert_equal [ @organization.id ], org_restaurants.pluck(:organization_id).uniq
    assert_equal [ @menu_item.id ], MenuItemPolicy::Scope.new(@organization_admin, MenuItem.all).resolve.pluck(:id)
    assert RestaurantPolicy.new(@organization_admin, @restaurant).update?
    assert RestaurantPolicy.new(@organization_admin, @restaurant).create?
    assert_not RestaurantPolicy.new(@organization_admin, @outside_restaurant).update?

    staff_restaurants = RestaurantPolicy::Scope.new(@staff, Restaurant.all).resolve
    assert_equal [ @restaurant.id ], staff_restaurants.pluck(:id)
    assert_equal [ @menu_item.id ], MenuItemPolicy::Scope.new(@staff, MenuItem.all).resolve.pluck(:id)
    assert MenuItemPolicy.new(@staff, @menu_item).create?
    assert MenuItemPolicy.new(@staff, @menu_item).update?
    assert MenuItemPolicy.new(@staff, @menu_item).archive?

    assert RestaurantPolicy.new(nil, @restaurant).index?
    assert RestaurantPolicy.new(nil, @restaurant).show?
    assert_equal Restaurant.all.order(:id).to_a,
      RestaurantPolicy::Scope.new(nil, Restaurant.all).resolve.order(:id).to_a
    assert MenuItemPolicy.new(nil, @menu_item).show?
    assert_equal MenuItem.all.order(:id).to_a,
      MenuItemPolicy::Scope.new(nil, MenuItem.all).resolve.order(:id).to_a
    assert MenuItemPolicy.new(@admin, @menu_item).destroy?
    assert RestaurantPolicy.new(@admin, @restaurant).connect?
  end

  test "order policies scope to owners, staff, selected organization, drivers, and admins" do
    assert OrderPolicy.new(@customer, @order).show?
    assert OrderPolicy.new(@customer, @order).review?
    assert_not OrderPolicy.new(@staff, @order).review?
    assert OrderPolicy.new(@staff, @order).create?
    assert OrderPolicy.new(@staff, @order).update?
    assert OrderPolicy.new(@staff, @order).advance?
    assert OrderPolicy.new(@staff, @order).cancel?
    assert OrderPolicy.new(@driver, @driver_order).advance?
    assert OrderPolicy.new(@driver, @driver_order).show?
    assert_not OrderPolicy.new(@driver, @driver_order).cancel?
    assert OrderPolicy.new(@admin, @order).assign?

    Current.organization = @organization
    scoped = OrderPolicy::Scope.new(@organization_admin, Order.all).resolve
    assert_includes scoped, @order
    assert_equal [ @driver_order.id ], OrderPolicy::Scope.new(@driver, Order.all).resolve.pluck(:id)
    assert_equal [ @order.id ], OrderPolicy::Scope.new(@customer, Order.all).resolve.pluck(:id)
    assert_equal Order.all.order(:id).to_a, OrderPolicy::Scope.new(@admin, Order.all).resolve.order(:id).to_a
    assert_empty OrderPolicy::Scope.new(nil, Order.all).resolve
    assert OrderPolicy.new(@admin, @order).update?
    assert OrderPolicy.new(@admin, @order).show?
    assert_not OrderPolicy.new(@staff, @order).show? if @staff.restaurants.empty?
  end

  test "review policies enforce ownership and organization scope without widening visibility" do
    assert ReviewPolicy.new(@customer, @review).update?
    assert ReviewPolicy.new(@customer, @review).destroy?
    assert ReviewPolicy.new(@customer, @review).create?
    assert ReviewPolicy.new(@admin, @review).destroy?
    assert ReviewPolicy.new(@customer, @review).show?
    assert ReviewPolicy.new(nil, @review).index?

    Current.organization = @organization
    assert ReviewPolicy.new(@organization_admin, @review).destroy?
    assert_equal [ @review.id ],
      ReviewPolicy::Scope.new(@organization_admin, Review.all.includes(:reviewable)).resolve.except(:includes).pluck(:id)
    assert_equal [ @review.id ], ReviewPolicy::Scope.new(@customer, Review.all).resolve.pluck(:id)
    assert_equal Review.all.order(:id).to_a, ReviewPolicy::Scope.new(nil, Review.all).resolve.order(:id).to_a
  end

  test "checkout and report policies enforce ownership and Reports access rules" do
    checkout = Checkout.create!(
      user: @customer,
      status: :paid,
      customer_name: "Policy Customer",
      customer_phone: "+15555550123",
      address_line1: "100 Main Street",
      city: "Townsville",
      region: "CA",
      postal_code: "90210",
      country_code: "US",
      total_amount_cents: 500
    )
    assert CheckoutPolicy.new(@customer, checkout).show?
    assert CheckoutPolicy.new(@customer, checkout).success?
    assert_not CheckoutPolicy.new(@staff, checkout).show?
    assert CheckoutPolicy.new(@customer, Checkout).create?
    assert CheckoutPolicy.new(nil, Checkout).create?
    assert_equal [ checkout.id ], CheckoutPolicy::Scope.new(@customer, Checkout.all).resolve.pluck(:id)
    assert_empty CheckoutPolicy::Scope.new(nil, Checkout.all).resolve

    report = Report.new(organization: @organization)
    schedule = ReportSchedule.new(organization: @organization, user: @organization_admin)
    assert ReportPolicy.new(@organization_admin, report).create?
    assert ReportPolicy.new(@organization_admin, report).show?
    assert ReportPolicy.new(@organization_admin, report).download?
    assert ReportPolicy.new(@organization_admin, Report).index?
    assert ReportSchedulePolicy.new(@organization_admin, schedule).create?
    assert ReportSchedulePolicy.new(@organization_admin, schedule).show?
    assert ReportSchedulePolicy.new(@organization_admin, schedule).update?
    assert ReportSchedulePolicy.new(@organization_admin, schedule).pause?
    assert ReportSchedulePolicy.new(@organization_admin, schedule).resume?
    assert ReportSchedulePolicy.new(@organization_admin, schedule).destroy?
    assert ReportSchedulePolicy.new(@organization_admin, ReportSchedule).index?
    assert_empty ReportPolicy::Scope.new(@organization_admin, Report.all).resolve
    assert_empty ReportSchedulePolicy::Scope.new(nil, ReportSchedule.all).resolve
  end

  test "invitation and membership policies enforce manager scope and current organization" do
    Current.organization = @organization
    invitation = @organization.invitations.create!(
      email_address: "invite-policy@example.test",
      role: :organization_admin,
      invited_by_user: @organization_admin
    )
    assert InvitationPolicy.new(@organization_admin, invitation).create?
    assert InvitationPolicy.new(@organization_admin, invitation).show?
    assert InvitationPolicy.new(@organization_admin, invitation).accept?
    assert InvitationPolicy.new(@organization_admin, invitation).resend?
    assert InvitationPolicy.new(@organization_admin, invitation).destroy?
    assert InvitationPolicy.new(@admin, invitation).index?
    assert InvitationPolicy.new(@organization_admin, Invitation).index?
    assert_equal [ invitation.id ],
      InvitationPolicy::Scope.new(@organization_admin, Invitation.all).resolve.pluck(:id)
    assert_equal Invitation.all.order(:id).to_a, InvitationPolicy::Scope.new(@admin, Invitation.all).resolve.order(:id).to_a

    membership = @organization.organization_memberships.find_by!(user: @organization_admin)
    Current.organization = @organization
    assert OrganizationMembershipPolicy.new(@organization_admin, membership).index?
    assert OrganizationMembershipPolicy.new(@organization_admin, membership).destroy?
    assert_equal [ membership.id ],
      OrganizationMembershipPolicy::Scope.new(@organization_admin, OrganizationMembership.all).resolve.pluck(:id)

    restaurant_membership = @restaurant.restaurant_memberships.find_by!(user: @staff)
    assert RestaurantMembershipPolicy.new(@organization_admin, restaurant_membership).destroy?
    assert_equal [ restaurant_membership.id ],
      RestaurantMembershipPolicy::Scope.new(@organization_admin, RestaurantMembership.all).resolve.pluck(:id)

    outside_invitation = @outside_organization.invitations.create!(
      email_address: "outside-policy@example.test",
      role: :organization_admin,
      invited_by_user: @organization_admin
    )
    assert_not InvitationPolicy.new(@organization_admin, outside_invitation).create?
    assert_not OrganizationMembershipPolicy.new(@staff, membership).destroy?
    assert_not RestaurantMembershipPolicy.new(@staff, restaurant_membership).destroy?
  end

  test "workspace and auxiliary policies distinguish roles and guests" do
    Current.organization = @organization
    Current.restaurant = @restaurant
    assert PlatformAdminPolicy.new(@admin, :platform_admin).access?
    assert_not PlatformAdminPolicy.new(@staff, :platform_admin).access?
    assert StaffWorkspacePolicy.new(@staff, :staff_workspace).access?
    assert OrganizationDashboardPolicy.new(@organization_admin, :organization_dashboard).show?
    assert StaffDashboardPolicy.new(@staff, :staff_dashboard).show?
    assert DriverWorkspacePolicy.new(@driver, :driver_workspace).access?
    assert_not DriverWorkspacePolicy.new(@customer, :driver_workspace).access?
    assert UserPolicy.new(@admin, User).create?
    assert UserPolicy.new(@admin, User).index?
    assert_empty UserPolicy::Scope.new(@staff, User.all).resolve
    assert SearchPolicy.new(nil, :search).index?
    assert ShoppingBasketPolicy.new(nil, :shopping_basket).show?
    assert ShoppingBasketPolicy.new(@customer, :shopping_basket).add_item?
    assert_not ShoppingBasketPolicy.new(@driver, :shopping_basket).show?
  end

  private

  def create_user(email_address, role: :customer, name: nil)
    User.create!(name: name, email_address: email_address, password: "password", role: role)
  end
end
