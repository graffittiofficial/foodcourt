class Notification < ApplicationRecord
  CATEGORY_EVENTS = {
    "reports" => %w[report_ready report_failed report_schedule_access_lost],
    "orders" => %w[paid_order order_status],
    "deliveries" => %w[driver_assigned picked_up delivered],
    "team" => %w[invitation_accepted membership_changed],
    "platform_operations" => %w[dispatch_needed order_cancelled stripe_action invitation_accepted report_failure_signal]
  }.freeze

  belongs_to :recipient, polymorphic: true

  scope :unread, -> { where(read_at: nil) }
  scope :unexpired, -> { where("expires_at > ?", Time.current) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  validates :category, inclusion: { in: CATEGORY_EVENTS.keys }
  validates :event_type, inclusion: { in: ->(notification) { CATEGORY_EVENTS.fetch(notification.category, []) } }
  validates :event_key, :title, :body, :expires_at, presence: true
  validates :path, format: { with: %r{\A/(?!/)} }, allow_nil: true
  validate :recipient_supports_category

  def read?
    read_at.present?
  end

  def mark_read!
    update!(read_at: Time.current) unless read?
  end

  def self.enabled_for?(recipient, category)
    preference = NotificationPreference.find_by(account: recipient, category: category)
    preference.nil? || preference.enabled?
  end

  private

  def recipient_supports_category
    return if category.blank? || recipient.nil?
    return if recipient.is_a?(AdminAccount) && category == "platform_operations"
    return if recipient.is_a?(User) && CATEGORY_EVENTS.except("platform_operations").key?(category)

    errors.add(:category, "is not available for this account")
  end
end
