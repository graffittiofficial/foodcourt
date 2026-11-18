class ApplicationController < ActionController::Base
  include Authentication
  include ErrorHandling
  include Pundit::Authorization

  after_action :verify_pundit_authorization
  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized
  skip_before_action :verify_authenticity_token
  def pundit_user
    Current.account
  end

  private

  def user_not_authorized
    head :forbidden
  end

  def verify_pundit_authorization
    return if pundit_policy_authorized? || pundit_policy_scoped?

    raise Pundit::AuthorizationNotPerformedError, self.class
  end

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  private

  def valid_request_origin?
    return true if Rails.env.development? && request.origin == "https://localhost:3000"

    super
  end
end
