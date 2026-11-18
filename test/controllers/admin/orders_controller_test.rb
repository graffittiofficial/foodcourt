require "test_helper"

class Admin::OrdersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @admin = AdminAccount.create!(email_address: "delivery-filter-admin@example.test", password: "password")
    @restaurant = create_restaurant(name: "Filter Bistro")
    @other_restaurant = create_restaurant(name: "Other Bistro")
    @driver = User.create!(
      name: "Alex Driver",
      email_address: "alex-driver@example.test",
      password: "password",
      role: :driver
    )
    @other_driver = User.create!(
      name: "Sam Driver",
      email_address: "sam-driver@example.test",
      password: "password",
      role: :driver
    )
    sign_in_as(@admin)
  end

  test "delivery filters are combined and display inline with assignable statuses only" do
    matching = create_delivery(
      restaurant: @restaurant,
      delivery_status: :assigned,
      driver: @driver,
      created_at: Time.current
    )
    create_delivery(
      restaurant: @other_restaurant,
      delivery_status: :assigned,
      driver: @other_driver,
      created_at: Time.current
    )
    create_delivery(
      restaurant: @restaurant,
      delivery_status: :unassigned,
      created_at: Time.current
    )
    create_delivery(
      restaurant: @restaurant,
      delivery_status: :assigned,
      driver: @driver,
      created_at: 10.days.ago
    )

    get admin_orders_path, params: {
      q: "Alex",
      range: "7",
      restaurant_id: @restaurant.id,
      delivery_status: "assigned",
      driver_id: @driver.id
    }

    assert_response :success
    assert_select "form[action='#{admin_orders_path}']" do
      assert_select "input[name='q']"
      assert_select "select[name='range']"
      assert_select "select[name='restaurant_id']"
      assert_select "select[name='delivery_status']"
      assert_select "select[name='driver_id']"
      assert_select "input[type='submit'][value='Apply filters']"
    end
    assert_select "article#order-#{matching.id}"
    assert_select "article h2", text: /Other Bistro/, count: 0
    assert_select "article h2", text: /Unassigned/, count: 0
  end

  test "delivery queue defaults to all assignable orders and paginates 25 rows" do
    26.times do |index|
      create_delivery(
        restaurant: @restaurant,
        delivery_status: index.even? ? :unassigned : :assigned,
        driver: index.even? ? nil : @driver,
        created_at: index.minutes.ago
      )
    end
    create_delivery(restaurant: @restaurant, delivery_status: :picked_up, driver: @driver)

    get admin_orders_path

    assert_response :success
    assert_select "article[id^='order-']", count: 25
    assert_select "a", text: "Next"

    get admin_orders_path, params: { page: 2 }

    assert_response :success
    assert_select "article[id^='order-']", count: 1
    assert_select "a", text: "Previous"
  end

  test "invalid delivery filters are rejected" do
    get admin_orders_path, params: { delivery_status: "delivered" }
    assert_response :bad_request

    get admin_orders_path, params: { driver_id: "999999" }
    assert_response :bad_request
  end

  test "Unassigned driver filter shows only unassigned deliveries" do
    unassigned = create_delivery(restaurant: @restaurant)
    create_delivery(restaurant: @restaurant, delivery_status: :assigned, driver: @driver)

    get admin_orders_path, params: { driver_id: "unassigned" }

    assert_response :success
    assert_select "article[id='order-#{unassigned.id}']"
    assert_select "article[id^='order-']", count: 1
    assert_select "select[name='driver_id'] option[selected][value='unassigned']"
  end

  test "assignment returns to the same filtered page" do
    orders = 26.times.map do |index|
      create_delivery(restaurant: @restaurant, created_at: index.minutes.ago)
    end
    order = orders.first

    patch admin_order_path(order), params: {
      order: { driver_id: @driver.id },
      return_filters: {
        range: "7",
        restaurant_id: @restaurant.id,
        delivery_status: "unassigned",
        driver_id: "unassigned",
        q: "Filter",
        page: "2"
      }
    }

    assert_redirected_to admin_orders_path(
      range: "7",
      restaurant_id: @restaurant.id,
      delivery_status: "unassigned",
      driver_id: "unassigned",
      q: "Filter",
      page: "2"
    )
    assert_equal @driver, order.reload.driver
  end

  private

  def create_delivery(restaurant:, delivery_status: :unassigned, driver: nil, created_at: Time.current)
    customer = User.create!(
      email_address: "delivery-customer-#{SecureRandom.hex(5)}@example.test",
      password: "password"
    )
    checkout = Checkout.create!(
      user: customer,
      status: :paid,
      customer_name: "Delivery Customer",
      customer_phone: "+15555550123",
      address_line1: "100 Main Street",
      city: "Townsville",
      region: "CA",
      postal_code: "90210",
      country_code: "US",
      total_amount_cents: 10_000
    )
    checkout_group = CheckoutGroup.create!(checkout:, restaurant:, distance_km: 3, delivery_fee: "2.50")
    order = Order.create!(
      restaurant:,
      checkout_group:,
      user: customer,
      customer_name: "Delivery Customer",
      status: :pending,
      delivery_status:,
      driver:
    )
    order.update!(created_at:)
    order
  end
end
