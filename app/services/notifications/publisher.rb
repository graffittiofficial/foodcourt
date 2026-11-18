module Notifications
  class Publisher
    class << self
      def paid_order(order)
        notify_user(
          order.user,
          category: "orders",
          event_type: "paid_order",
          event_key: "order:#{order.id}:paid",
          title: "Order received",
          body: "Your order from #{order.restaurant.name} has been received.",
          path: Rails.application.routes.url_helpers.order_path(order)
        )

        restaurant_managers(order.restaurant).each do |recipient|
          notify_user(
            recipient,
            category: "orders",
            event_type: "paid_order",
            event_key: "order:#{order.id}:paid",
            title: "New paid order",
            body: "A new paid order was placed with #{order.restaurant.name}.",
            path: Rails.application.routes.url_helpers.admin_order_history_path
          )
        end

        return unless order.checkout_group.present? && order.driver.nil? && order.delivery_status == "unassigned"

        notify_admins(
          event_type: "dispatch_needed",
          event_key: "order:#{order.id}:dispatch-needed",
          title: "Order needs driver assignment",
          body: "A paid order from #{order.restaurant.name} is waiting for a driver.",
          path: Rails.application.routes.url_helpers.admin_orders_path
        )
      end

      def order_status_changed(order)
        notify_user(
          order.user,
          category: "orders",
          event_type: "order_status",
          event_key: "order:#{order.id}:status:#{order.status}:#{order.updated_at.to_i}",
          title: "Order update",
          body: "Your order from #{order.restaurant.name} is now #{order.status.humanize.downcase}.",
          path: Rails.application.routes.url_helpers.order_path(order)
        )

        return unless order.status == "cancelled" && order.checkout_group.present?

        notify_admins(
          event_type: "order_cancelled",
          event_key: "order:#{order.id}:cancelled:#{order.updated_at.to_i}",
          title: "Paid order cancelled",
          body: "A paid order from #{order.restaurant.name} was cancelled.",
          path: Rails.application.routes.url_helpers.admin_order_history_path
        )
      end

      def delivery_changed(order, previous_driver_id:, previous_delivery_status:)
        if order.driver_id.present? && order.driver_id != previous_driver_id
          notify_user(
            order.driver,
            category: "deliveries",
            event_type: "driver_assigned",
            event_key: "order:#{order.id}:driver:#{order.driver_id}:#{order.updated_at.to_i}",
            title: "Delivery assigned",
            body: "A delivery from #{order.restaurant.name} was assigned to you.",
            path: Rails.application.routes.url_helpers.driver_root_path
          )
          notify_user(
            order.user,
            category: "deliveries",
            event_type: "driver_assigned",
            event_key: "order:#{order.id}:driver:#{order.driver_id}:#{order.updated_at.to_i}",
            title: "Driver assigned",
            body: "A driver has been assigned to your order from #{order.restaurant.name}.",
            path: Rails.application.routes.url_helpers.order_path(order)
          )
        end

        return if previous_delivery_status == order.delivery_status

        event_type = { "picked_up" => "picked_up", "delivered" => "delivered" }[order.delivery_status]
        return unless event_type

        notify_user(
          order.user,
          category: "deliveries",
          event_type: event_type,
          event_key: "order:#{order.id}:delivery:#{order.delivery_status}:#{order.updated_at.to_i}",
          title: event_type == "picked_up" ? "Order picked up" : "Order delivered",
          body: event_type == "picked_up" ? "Your order from #{order.restaurant.name} is on its way." : "Your order from #{order.restaurant.name} has been delivered.",
          path: Rails.application.routes.url_helpers.order_path(order)
        )
      end

      def report_ready(report)
        authorized_report_recipients(report).each do |recipient|
          publish_user(
            recipient,
            category: "reports",
            event_type: "report_ready",
            event_key: "report:#{report.id}:ready",
            title: "Report ready",
            body: "Your #{report.category.humanize.downcase} report is ready to download.",
            path: Rails.application.routes.url_helpers.report_path(report)
          )
        end
      end

      def report_failed(report)
        authorized_recipients = authorized_report_recipients(report)
        recipients = authorized_recipients.dup
        recipients << report.requester if report.requester.is_a?(User)
        recipients.uniq.each do |recipient|
          publish_user(
            recipient,
            category: "reports",
            event_type: "report_failed",
            event_key: "report:#{report.id}:failed",
            title: "Report generation failed",
            body: "Your report could not be generated.",
            path: authorized_recipients.include?(recipient) ? Rails.application.routes.url_helpers.report_path(report) : nil
          )
        end

        notify_admins(
          event_type: "report_failure_signal",
          event_key: "report:#{report.id}:platform-failure",
          title: "Report generation failure",
          body: "A report generation task failed. No report details are included in this alert."
        )
      end

      def report_schedule_access_lost(schedule)
        publish_user(
          schedule.user,
          category: "reports",
          event_type: "report_schedule_access_lost",
          event_key: "report-schedule:#{schedule.id}:access-lost",
          title: "Scheduled report paused",
          body: "A scheduled report was paused because its owner no longer has access to the report scope.",
          path: Rails.application.routes.url_helpers.reports_path
        )
      end

      def invitation_accepted(invitation, invited_user:)
        if invitation.invited_by_admin
          notify_admin(
            invitation.invited_by_admin,
            event_type: "invitation_accepted",
            event_key: "invitation:#{invitation.id}:accepted",
            title: "Organization invitation accepted",
            body: "An organization invitation was accepted.",
            path: Rails.application.routes.url_helpers.admin_organizations_path
          )
        else
          organization_managers(invitation.organization).each do |recipient|
            publish_user(
              recipient,
              category: "team",
              event_type: "invitation_accepted",
              event_key: "invitation:#{invitation.id}:accepted",
              title: "Invitation accepted",
              body: "An invitation to #{invitation.organization.name} was accepted.",
              path: Rails.application.routes.url_helpers.organization_admin_root_path
            )
          end
        end

        membership_changed(
          invited_user,
          invitation.organization,
          event_key: "invitation:#{invitation.id}:membership-created",
          body: "Your access to #{invitation.organization.name} was added."
        )
      end

      def membership_removed(user, organization, event_key:)
        recipients = [ user, *organization_managers(organization) ].compact.uniq
        recipients.each do |recipient|
          publish_user(
            recipient,
            category: "team",
            event_type: "membership_changed",
            event_key: event_key,
            title: "Team access changed",
            body: "A team membership for #{organization.name} was removed."
          )
        end
      end

      def membership_changed(user, organization, event_key:, body:)
        recipients = [ user, *organization_managers(organization) ].compact.uniq
        recipients.each do |recipient|
          publish_user(
            recipient,
            category: "team",
            event_type: "membership_changed",
            event_key: event_key,
            title: "Team access changed",
            body: body
          )
        end
      end

      def stripe_action_needed(restaurant)
        notify_admins(
          event_type: "stripe_action",
          event_key: "stripe-onboarding:#{restaurant.id}:#{restaurant.stripe_account_id}:#{restaurant.updated_at.to_i}",
          title: "Stripe onboarding needs attention",
          body: "Stripe onboarding for #{restaurant.name} could not be completed.",
          path: Rails.application.routes.url_helpers.edit_admin_restaurant_path(restaurant)
        )
      end

      private

      def authorized_report_recipients(report)
        (report.report_deliveries.includes(:user).map(&:user).compact + [ report.requester ].compact)
          .uniq
          .select { |recipient| report.accessible_by?(recipient) }
      end

      def restaurant_managers(restaurant)
        staff = RestaurantMembership.where(restaurant: restaurant).includes(:user).map(&:user)
        managers = organization_managers(restaurant.organization)
        (staff + managers).uniq
      end

      def organization_managers(organization)
        OrganizationMembership.where(organization: organization).includes(:user).map(&:user)
      end

      def notify_user(recipient, category:, event_type:, event_key:, title:, body:, path: nil)
        return unless recipient.is_a?(User)

        publish_user(recipient, category:, event_type:, event_key:, title:, body:, path:)
      end

      def publish_user(recipient, category:, event_type:, event_key:, title:, body:, path: nil)
        publish(recipient, category:, event_type:, event_key:, title:, body:, path:)
      end

      def notify_admins(event_type:, event_key:, title:, body:, path: nil)
        AdminAccount.find_each do |recipient|
          notify_admin(recipient, event_type:, event_key:, title:, body:, path:)
        end
      end

      def notify_admin(recipient, event_type:, event_key:, title:, body:, path: nil)
        return unless recipient.is_a?(AdminAccount)

        publish(recipient, category: "platform_operations", event_type:, event_key:, title:, body:, path:)
      end

      def publish(recipient, category:, event_type:, event_key:, title:, body:, path: nil)
        return unless NotificationPreference.enabled_for?(recipient, category)

        Notification.create_or_find_by!(recipient: recipient, event_key: event_key) do |notification|
          notification.assign_attributes(
            category: category,
            event_type: event_type,
            title: title,
            body: body,
            path: path,
            expires_at: 1.year.from_now
          )
        end
      end
    end
  end
end
