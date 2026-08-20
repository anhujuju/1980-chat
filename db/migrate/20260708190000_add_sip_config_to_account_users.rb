class AddSipConfigToAccountUsers < ActiveRecord::Migration[7.1]
  def change
    add_column :account_users, :sip_config, :jsonb, default: {}, null: false
  end
end
