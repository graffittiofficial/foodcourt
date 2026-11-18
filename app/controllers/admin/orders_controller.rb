module Admin
  class OrdersController < BaseController
    PAGE_SIZE = 25
    DATE_RANGES = { "7" => 7, "30" => 30, "90" => 90 }.freeze
    FILTER_KEYS = %i[q range restaurant_id delivery_status driver_id page].freeze

    def index
      filters = params.permit(*FILTER_KEYS)
      return head(:bad_request) unless valid_filter_values?(filters)

      @query = filters[:q].to_s.strip
      @range = filters[:range].presence
      @restaurant_id = filters[:restaurant_id].presence
      @delivery_status = filters[:delivery_status].presence
      @driver_id = filters[:driver_id].presence
      @restaurants = policy_scope(Restaurant.order(:name))
      @drivers = policy_scope(User.driver.order(:name, :email_address))

      orders = Search::Filter.orders(
        Order.includes(:restaurant, :user, :driver, checkout_group: :checkout),
        @query
      )
        .where.not(checkout_group_id: nil)
        .where(delivery_status: %i[unassigned assigned])
      if @range
        start_date = Time.zone.today - (DATE_RANGES.fetch(@range) - 1)
        orders = orders.where(created_at: start_date.in_time_zone.beginning_of_day...Time.zone.tomorrow.beginning_of_day)
      end
      orders = orders.where(restaurant_id: @restaurant_id) if @restaurant_id
      orders = orders.where(delivery_status: @delivery_status) if @delivery_status
      if @driver_id == "unassigned"
        orders = orders.where(driver_id: nil, delivery_status: :unassigned)
      elsif @driver_id.present?
        orders = orders.where(driver_id: @driver_id, delivery_status: :assigned)
      end

      orders = policy_scope(orders).order(created_at: :desc, id: :desc)
      @total_count = orders.count
      @total_pages = [ (@total_count + PAGE_SIZE - 1) / PAGE_SIZE, 1 ].max
      @page = [ page_number(filters[:page]), @total_pages ].min
      @orders = orders.limit(PAGE_SIZE).offset((@page - 1) * PAGE_SIZE)
      @query_params = filters.to_h.except("page").compact_blank
      @return_filters = @query_params.merge("page" => @page)
    rescue ArgumentError, TypeError
      head :bad_request
    end

    def update
      @order = Order.find(params[:id])
      previous_driver_id = @order.driver_id
      previous_delivery_status = @order.delivery_status
      driver_id = params.require(:order).permit(:driver_id)[:driver_id]
      raise ActiveRecord::RecordNotFound unless @order.checkout_group
      unless @order.unassigned? || @order.assigned?
        @order.errors.add(:delivery_status, "can only be assigned before pickup")
        raise ActiveRecord::RecordInvalid, @order
      end

      if driver_id.blank?
        @order.update!(driver: nil, delivery_status: :unassigned)
      else
        driver = User.driver.find(driver_id)
        @order.update!(driver: driver, delivery_status: :assigned)
      end
      Notifications::Publisher.delivery_changed(
        @order,
        previous_driver_id: previous_driver_id,
        previous_delivery_status: previous_delivery_status
      )

      filters = params.fetch(:return_filters, ActionController::Parameters.new)
        .permit(*FILTER_KEYS).to_h.symbolize_keys
      if valid_filter_values?(filters)
        redirect_to admin_orders_path(**filters), notice: "Delivery assignment updated."
      else
        redirect_to admin_orders_path, notice: "Delivery assignment updated. Invalid filters were cleared."
      end
    rescue ActiveRecord::RecordInvalid => error
      redirect_to admin_orders_path, alert: error.record.errors.full_messages.to_sentence
    end

    private

    def valid_filter_values?(filters)
      range = filters[:range].presence
      return false if range && !DATE_RANGES.key?(range)
      return false if filters[:delivery_status].present? && !%w[unassigned assigned].include?(filters[:delivery_status])

      restaurant_id = filters[:restaurant_id].to_s
      return false if filters[:restaurant_id].present? &&
        (!restaurant_id.match?(/\A[1-9]\d*\z/) || !policy_scope(Restaurant).exists?(id: restaurant_id))

      driver_id = filters[:driver_id].to_s
      return false if filters[:driver_id].present? && driver_id != "unassigned" &&
        (!driver_id.match?(/\A[1-9]\d*\z/) || !policy_scope(User.driver).exists?(id: driver_id))

      page_number(filters[:page]) if filters[:page].present?
      true
    rescue ArgumentError, TypeError
      false
    end

    def page_number(value)
      page = Integer((value.presence || 1).to_s, 10)
      raise ArgumentError unless page.positive?

      page
    end
  end
end
