class CreateCampaignDeliveries < ActiveRecord::Migration[7.1]
  def change
    create_campaign_deliveries
    add_campaign_delivery_indexes
  end

  private

  def create_campaign_deliveries
    create_table :campaign_deliveries do |t|
      add_references(t)
      add_delivery_fields(t)
      t.timestamps
    end
  end

  def add_references(table)
    table.references :account, null: false, foreign_key: true, index: true
    table.references :campaign, null: false, foreign_key: true, index: true
    table.references :inbox, null: false, foreign_key: true, index: true
    table.references :contact, foreign_key: { on_delete: :nullify }, index: true
    table.references :conversation, foreign_key: { on_delete: :nullify }, index: true
    table.references :message, foreign_key: { on_delete: :nullify }, index: true
  end

  def add_delivery_fields(table)
    add_delivery_identity(table)
    add_delivery_timestamps(table)
    add_delivery_result(table)
  end

  def add_delivery_identity(table)
    table.string :recipient, null: false
    table.string :provider_message_id
    table.integer :status, null: false, default: 0
  end

  def add_delivery_timestamps(table)
    %i[sent_at delivered_at read_at failed_at responded_at last_response_at].each { |column| table.datetime column }
  end

  def add_delivery_result(table)
    table.integer :response_count, null: false, default: 0
    table.string :error_code
    table.text :error_message
    table.jsonb :metadata, null: false, default: {}
  end

  def add_campaign_delivery_indexes
    add_index :campaign_deliveries, [:campaign_id, :recipient], unique: true
    add_index :campaign_deliveries, [:account_id, :sent_at]
    add_index :campaign_deliveries, [:campaign_id, :status]
    add_index :campaign_deliveries, :provider_message_id
    add_index :campaign_deliveries, :responded_at
  end
end
