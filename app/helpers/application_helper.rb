module ApplicationHelper
  def notification_unread_count
    return 0 unless Current.account

    @notification_unread_count ||= Notification.unread.unexpired.where(recipient: Current.account).count
  end
end
