require "test_helper"

class NotificationTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(name: "Customer", email_address: "notify-customer@example.test", password: "password")
    @admin = AdminAccount.create!(email_address: "notify-admin@example.test", password: "password")
  end

  test "notification categories are enabled by default and can be disabled per account" do
    assert NotificationPreference.enabled_for?(@user, "orders")
    assert NotificationPreference.enabled_for?(@admin, "platform_operations")
    assert_equal %w[deliveries orders reports team], NotificationPreference.available_categories_for(@user).sort
    assert_equal [ "platform_operations" ], NotificationPreference.available_categories_for(@admin)

    NotificationPreference.create!(account: @user, category: "orders", enabled: false)

    assert_not NotificationPreference.enabled_for?(@user, "orders")
    assert NotificationPreference.enabled_for?(@user, "reports")
  end

  test "notification records retain their recipient, read state, and expiry" do
    notification = Notification.create!(
      recipient: @user,
      category: "orders",
      event_type: "paid_order",
      event_key: "order:1:paid",
      title: "Order received",
      body: "Your order was received.",
      path: "/orders/1",
      expires_at: 1.year.from_now
    )

    assert_not notification.read?
    assert_includes Notification.unread.unexpired, notification

    notification.mark_read!

    assert notification.reload.read?
    assert_empty Notification.unread.where(id: notification.id)
  end

  test "notification categories cannot cross account types and links must be local" do
    invalid_category = Notification.new(
      recipient: @admin,
      category: "reports",
      event_type: "report_ready",
      event_key: "report:1:ready",
      title: "Report ready",
      body: "A report is ready.",
      expires_at: 1.year.from_now
    )
    external_path = Notification.new(
      recipient: @user,
      category: "orders",
      event_type: "paid_order",
      event_key: "order:2:paid",
      title: "Order received",
      body: "Your order was received.",
      path: "https://example.test/orders/2",
      expires_at: 1.year.from_now
    )

    assert_not invalid_category.valid?
    assert_not external_path.valid?
  end
end
