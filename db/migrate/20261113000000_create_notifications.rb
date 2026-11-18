class CreateNotifications < ActiveRecord::Migration[8.1]
  def change
    create_table :notifications do |t|
      t.references :recipient, polymorphic: true, null: false, index: false
      t.string :category, null: false
      t.string :event_type, null: false
      t.string :event_key, null: false
      t.string :title, null: false
      t.text :body, null: false
      t.string :path
      t.datetime :read_at
      t.datetime :expires_at, null: false

      t.timestamps
    end

    add_index :notifications, [ :recipient_type, :recipient_id, :created_at ], name: "index_notifications_on_recipient_and_created_at"
    add_index :notifications, [ :recipient_type, :recipient_id, :read_at ], name: "index_notifications_on_recipient_and_read_at"
    add_index :notifications, :expires_at
    add_index :notifications, [ :recipient_type, :recipient_id, :event_key ], unique: true, name: "index_notifications_on_recipient_and_event_key"

    create_table :notification_preferences do |t|
      t.references :account, polymorphic: true, null: false, index: false
      t.string :category, null: false
      t.boolean :enabled, null: false, default: true

      t.timestamps
    end

    add_index :notification_preferences, [ :account_type, :account_id, :category ],
      unique: true, name: "index_notification_preferences_on_account_and_category"
  end
end
