module Driver
  class BaseController < ApplicationController
    before_action :authorize_driver_workspace

    private

    def authorize_driver_workspace
      authorize :driver_workspace, :access?
      case [ controller_name, action_name ]
      when [ "deliveries", "index" ]
        policy_scope(Order)
      when [ "deliveries", "advance" ]
        authorize policy_scope(Order).find(params[:id]), :advance?
      end
    end
    before_action :require_driver

    private

    def require_driver
      return if Current.account.is_a?(User) && Current.account.driver?

      head :forbidden
    end
  end
end
