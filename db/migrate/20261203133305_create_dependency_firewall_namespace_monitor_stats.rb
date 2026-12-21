# frozen_string_literal: true

class CreateDependencyFirewallNamespaceMonitorStats < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    create_table :dependency_firewall_namespace_monitor_stats do |t|
      t.bigint :namespace_id, null: false
      t.bigint :malicious_events, null: false, default: 0
      t.bigint :vulnerability_events, null: false, default: 0
      t.bigint :license_events, null: false, default: 0
      t.timestamps_with_timezone null: false
      t.integer :malicious_packages, null: false, default: 0
      t.integer :vulnerability_packages, null: false, default: 0
      t.integer :license_packages, null: false, default: 0
      t.integer :ledger_rows, null: false, default: 0

      t.index :namespace_id, unique: true, name: 'i_dep_fw_namespace_monitor_stats_unique'
    end
  end
end
