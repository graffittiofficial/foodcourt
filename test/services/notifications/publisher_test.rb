require "test_helper"

class Notifications::PublisherTest < ActiveSupport::TestCase
  setup do
    @organization = create_organization(name: "Notifications Organization")
    @restaurant = create_restaurant(name: "Notifications Restaurant", organization: @organization)
    @customer = User.create!(name: "Customer", email_address: "publisher-customer@example.test", password: "password")
    @manager = User.create!(name: "Manager", email_address: "publisher-manager@example.test", password: "password")
    OrganizationMembership.create!(organization: @organization, user: @manager)
    @staff = create_staff(email_address: "publisher-staff@example.test", restaurants: [ @restaurant ])
    @driver = User.create!(name: "Driver", email_address: "publisher-driver@example.test", password: "password", role: :driver)
    @platform_admin = AdminAccount.create!(email_address: "publisher-admin@example.test", password: "password")
  end

  test "paid orders, status changes, and delivery milestones notify the relevant accounts" do
    order = create_checkout_order

    Notifications::Publisher.paid_order(order)
    Notifications::Publisher.paid_order(order)

    assert_notification(@customer, "orders", "paid_order")
    assert_notification(@staff, "orders", "paid_order")
    assert_notification(@manager, "orders", "paid_order")
    assert_notification(@platform_admin, "platform_operations", "dispatch_needed")
    assert_equal 1, Notification.where(recipient: @customer, event_key: "order:#{order.id}:paid").count
    assert_in_delta 1.year.from_now, Notification.find_by!(recipient: @customer, event_key: "order:#{order.id}:paid").expires_at, 2.seconds

    previous_driver_id = order.driver_id
    previous_delivery_status = order.delivery_status
    order.update!(driver: @driver, delivery_status: :assigned)
    Notifications::Publisher.delivery_changed(
      order,
      previous_driver_id: previous_driver_id,
      previous_delivery_status: previous_delivery_status
    )
    assert_notification(@driver, "deliveries", "driver_assigned")
    assert_notification(@customer, "deliveries", "driver_assigned")

    previous_delivery_status = order.delivery_status
    order.update!(delivery_status: :picked_up)
    Notifications::Publisher.delivery_changed(
      order,
      previous_driver_id: @driver.id,
      previous_delivery_status: previous_delivery_status
    )
    assert_notification(@customer, "deliveries", "picked_up")

    order.update!(status: :preparing)
    Notifications::Publisher.order_status_changed(order)
    assert_notification(@customer, "orders", "order_status")

    order.update!(status: :cancelled)
    Notifications::Publisher.order_status_changed(order)
    assert_notification(@platform_admin, "platform_operations", "order_cancelled")
  end

  test "report completion and failure go to current recipients with a generic platform failure alert" do
    report = Report.create!(
      requester: @manager,
      organization: @organization,
      restaurant: @restaurant,
      category: "finance",
      status: "completed",
      start_date: Date.current - 1.day,
      end_date: Date.current,
      expires_at: 30.days.from_now
    )
    report.report_deliveries.create!(user: @staff)

    Notifications::Publisher.report_ready(report)
    assert_notification(@manager, "reports", "report_ready")
    assert_notification(@staff, "reports", "report_ready")

    Notifications::Publisher.report_failed(report)
    assert_notification(@platform_admin, "platform_operations", "report_failure_signal")
    admin_notification = Notification.find_by!(recipient: @platform_admin, event_type: "report_failure_signal")
    assert_nil admin_notification.path
    assert_not_includes admin_notification.body, @organization.name
  end

  test "invitation, membership removal, and Stripe action notify their intended recipients" do
    invitation = @organization.invitations.new(
      email_address: "accepted-invite@example.test",
      role: :staff,
      invited_by_user: @manager,
      token_digest: Digest::SHA256.hexdigest("invitation-token"),
      expires_at: 7.days.from_now
    )
    invitation.invitation_restaurants.build(restaurant: @restaurant)
    invitation.save!
    invited_user = User.create!(name: "Invited", email_address: invitation.email_address, password: "password")

    Notifications::Publisher.invitation_accepted(invitation, invited_user: invited_user)
    assert_notification(@manager, "team", "invitation_accepted")
    assert_notification(invited_user, "team", "membership_changed")

    admin_invitation = @organization.invitations.create!(
      email_address: "platform-invite@example.test",
      role: :organization_admin,
      invited_by_admin: @platform_admin,
      token_digest: Digest::SHA256.hexdigest("platform-invitation-token"),
      expires_at: 7.days.from_now
    )
    platform_invitee = User.create!(
      name: "Platform Invitee",
      email_address: admin_invitation.email_address,
      password: "password"
    )
    OrganizationMembership.create!(organization: @organization, user: platform_invitee)
    Notifications::Publisher.invitation_accepted(admin_invitation, invited_user: platform_invitee)
    assert_notification(@platform_admin, "platform_operations", "invitation_accepted")
    assert_notification(platform_invitee, "team", "membership_changed")

    Notifications::Publisher.membership_removed(
      @staff,
      @organization,
      event_key: "membership:#{@staff.id}:removed"
    )
    assert_notification(@staff, "team", "membership_changed")

    Notifications::Publisher.stripe_action_needed(@restaurant)
    assert_notification(@platform_admin, "platform_operations", "stripe_action")
  end

  test "a schedule disabled after access loss notifies its owner" do
    schedule = Struct.new(:id, :user).new(86, @manager)

    Notifications::Publisher.report_schedule_access_lost(schedule)

    assert_notification(@manager, "reports", "report_schedule_access_lost")
  end

  private

  def create_checkout_order
    checkout = Checkout.create!(
      user: @customer,
      status: :paid,
      customer_name: "Customer",
      customer_phone: "+15555550123",
      address_line1: "100 Main Street",
      city: "Townsville",
      region: "CA",
      postal_code: "90210",
      country_code: "US",
      total_amount_cents: 1000
    )
    checkout_group = CheckoutGroup.create!(checkout: checkout, restaurant: @restaurant, distance_km: 3, delivery_fee: "2.50")
    Order.create!(
      restaurant: @restaurant,
      checkout_group: checkout_group,
      user: @customer,
      customer_name: "Customer"
    )
  end

  def assert_notification(recipient, category, event_type)
    assert Notification.exists?(recipient: recipient, category: category, event_type: event_type)
  end
end
