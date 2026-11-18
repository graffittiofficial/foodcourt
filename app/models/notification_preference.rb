class NotificationPreference < ApplicationRecord
  LABELS = {
    "reports" => "Reports",
    "orders" => "Orders",
    "deliveries" => "Deliveries",
    "team" => "Team updates",
    "platform_operations" => "Platform operations"
  }.freeze

  DESCRIPTIONS = {
    "reports" => "Reports ready or failed, and scheduled reports disabled after access changes.",
    "orders" => "Paid orders and customer-facing order status updates.",
    "deliveries" => "Driver assignment and delivery progress.",
    "team" => "Invitation acceptance and membership or role changes.",
    "platform_operations" => "Dispatch, order exceptions, Stripe onboarding, invitation, and report health alerts."
  }.freeze

  belongs_to :account, polymorphic: true

  validates :category, inclusion: { in: ->(preference) { available_categories_for(preference.account) } }
  validates :category, uniqueness: { scope: [ :account_type, :account_id ] }

  def self.available_categories_for(account)
    return [] if account.nil?
    return [ "platform_operations" ] if account.is_a?(AdminAccount)
    return Notification::CATEGORY_EVENTS.except("platform_operations").keys if account.is_a?(User)

    []
  end

  def self.enabled_for?(account, category)
    preference = find_by(account: account, category: category)
    preference.nil? || preference.enabled?
  end
end
