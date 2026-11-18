require "test_helper"

class NotificationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Notify User", email_address: "notify-user@example.test", password: "password")
  end

  test "users see only their notifications and can mark one read" do
    own_notification = create_notification(@user, "own")
    other_user = User.create!(name: "Other", email_address: "other-notify@example.test", password: "password")
    other_notification = create_notification(other_user, "other")
    sign_in_as(@user)

    get notifications_path

    assert_response :success
    assert_includes response.body, "Own notification"
    assert_not_includes response.body, "Other notification"

    patch read_notification_path(other_notification)
    assert_response :not_found

    patch read_notification_path(own_notification)

    assert_redirected_to notifications_path
    assert own_notification.reload.read?
  end

  test "users can save category preferences and categories default on" do
    sign_in_as(@user)

    get notification_settings_path

    assert_response :success
    assert_select "h1", "Notification settings"
    assert NotificationPreference.enabled_for?(@user, "reports")

    patch notification_settings_path, params: {
      preferences: {
        "reports" => "0",
        "orders" => "1",
        "deliveries" => "1",
        "team" => "0"
      }
    }

    assert_redirected_to notification_settings_path
    assert_not NotificationPreference.enabled_for?(@user, "reports")
    assert NotificationPreference.enabled_for?(@user, "orders")
    assert_not NotificationPreference.enabled_for?(@user, "team")
  end

  test "platform admins see only platform operations preferences and their own inbox" do
    admin = AdminAccount.create!(email_address: "notification-admin@example.test", password: "password")
    notification = Notification.create!(
      recipient: admin,
      category: "platform_operations",
      event_type: "dispatch_needed",
      event_key: "order:42:dispatch-needed",
      title: "Dispatch needed",
      body: "A paid order needs a driver.",
      expires_at: 1.year.from_now
    )
    sign_in_as(admin, select_restaurant: false)

    get notifications_path

    assert_response :success
    assert_includes response.body, "Dispatch needed"

    get notification_settings_path

    assert_response :success
    assert_select "input[name='preferences[platform_operations]']"
    assert_select "input[name='preferences[orders]']", count: 0

    patch read_notification_path(notification)
    assert notification.reload.read?
  end

  test "expired notifications are removed by the retention job" do
    notification = create_notification(@user, "expired")
    notification.update!(expires_at: 1.second.ago)

    PurgeExpiredNotificationsJob.perform_now

    assert_not Notification.exists?(notification.id)
  end

  private

  def create_notification(recipient, key)
    Notification.create!(
      recipient: recipient,
      category: "orders",
      event_type: "paid_order",
      event_key: key,
      title: key == "own" ? "Own notification" : "Other notification",
      body: "Order update.",
      expires_at: 1.year.from_now
    )
  end
end
