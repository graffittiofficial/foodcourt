module Driver
  class DeliveriesController < BaseController
    before_action :set_order, only: :advance

    def index
      @query = params[:q].to_s.strip
      @orders = Search::Filter.orders(Current.account.assigned_orders,
        @query,
        include_driver: false)
        .includes(:restaurant, { order_items: :menu_item }, checkout_group: :checkout)
        .order(created_at: :desc)
      @orders = policy_scope(@orders)
    end

    def advance
      previous_driver_id = @order.driver_id
      previous_delivery_status = @order.delivery_status
      next_status = {
        "assigned" => :picked_up,
        "picked_up" => :delivered
      }[@order.delivery_status]

      if next_status && @order.update_delivery_status(next_status)
        Notifications::Publisher.delivery_changed(
          @order,
          previous_driver_id: previous_driver_id,
          previous_delivery_status: previous_delivery_status
        )
        redirect_to driver_root_path, notice: "Delivery status updated to #{@order.delivery_status.humanize}."
      else
        redirect_to driver_root_path, alert: @order.errors.full_messages.to_sentence.presence || "This delivery cannot be advanced."
      end
    end

    private

    def set_order
      @order = Current.account.assigned_orders.find(params[:id])
    end
  end
end
