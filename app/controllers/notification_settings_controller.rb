class NotificationSettingsController < ApplicationController
  before_action -> { authorize NotificationPreference, action_name == "show" ? :show? : :update? }

  def show
    load_preferences
  end

  def update
    categories = NotificationPreference.available_categories_for(Current.account)
    submitted_preferences = params.require(:preferences).permit(*categories)
    unknown_categories = params.require(:preferences).keys - categories
    raise ActionController::BadRequest, "Unknown notification category" if unknown_categories.any?

    NotificationPreference.transaction do
      categories.each do |category|
        preference = NotificationPreference.find_or_initialize_by(account: Current.account, category: category)
        preference.update!(enabled: ActiveModel::Type::Boolean.new.cast(submitted_preferences[category]))
      end
    end
    redirect_to notification_settings_path, notice: "Notification preferences saved."
  rescue ActiveRecord::RecordInvalid
    load_preferences
    render :show, status: :unprocessable_entity
  end

  private

  def load_preferences
    @preferences = NotificationPreference.available_categories_for(Current.account).index_with do |category|
      NotificationPreference.enabled_for?(Current.account, category)
    end
  end
end
