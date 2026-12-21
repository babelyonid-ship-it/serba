# frozen_string_literal: true

class CreateDependencyFirewallMonitoredPackages < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    create_table :dependency_firewall_monitored_packages do |t|
      t.bigint :project_id, null: false
      t.bigint :namespace_id, null: false
      t.bigint :events_count, null: false, default: 0
      t.datetime_with_timezone :first_seen_at, null: false
      t.datetime_with_timezone :last_seen_at, null: false
      t.timestamps_with_timezone null: false
      t.integer :category, limit: 2, null: false
      t.integer :severity, limit: 2
      t.text :identifier, null: false, limit: 512

      t.index [:project_id, :category, :identifier], unique: true, name: 'i_dep_fw_monitored_packages_unique'
      t.index [:namespace_id, :category, :identifier], name: 'i_dep_fw_monitored_packages_namespace_identifier'
      t.index [:namespace_id, :category, :last_seen_at, :id], name: 'i_dep_fw_monitored_packages_namespace_last_seen'

      t.check_constraint 'severity IS NULL OR category = 1', name: 'check_dep_fw_monitored_packages_severity_category'
    end
  end
end
