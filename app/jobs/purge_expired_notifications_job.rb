class PurgeExpiredNotificationsJob < ApplicationJob
  queue_as :default

  def perform
    Notification.where(expires_at: ..Time.current).delete_all
  end
end
