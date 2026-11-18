class NotificationsController < ApplicationController
  before_action -> { authorize Notification, :index? }, only: :index
  before_action :set_notification, only: :read

  def index
    @notifications = policy_scope(Notification).unexpired.newest_first
  end

  def read
    authorize @notification, :mark_read?
    @notification.mark_read!
    redirect_to notifications_path, notice: "Notification marked as read."
  end

  private

  def set_notification
    @notification = policy_scope(Notification).find(params[:id])
  end
end
