# frozen_string_literal: true

Gitlab::Seeder.quiet do
  model = Security::DependencyFirewallNamespaceMonitorStat

  figures = [
    {
      malicious_events: 3, vulnerability_events: 3, license_events: 0,
      malicious_packages: 1, vulnerability_packages: 2, license_packages: 1, ledger_rows: 4
    },
    {
      malicious_events: 0, vulnerability_events: 0, license_events: 0,
      malicious_packages: 0, vulnerability_packages: 0, license_packages: 0, ledger_rows: 0
    },
    {
      malicious_events: 12, vulnerability_events: 40, license_events: 7,
      malicious_packages: 2, vulnerability_packages: 9, license_packages: 3, ledger_rows: 21
    }
  ]

  now = Time.current

  rows = Group.top_level.order(:id).limit(figures.size).pluck(:id).each_with_index.map do |namespace_id, index|
    figures[index].merge(namespace_id: namespace_id, created_at: now, updated_at: now)
  end

  if rows.empty?
    puts "\nSkipped dependency_firewall_namespace_monitor_stats: no top-level group"
  else
    inserted = model.insert_all(rows, unique_by: :i_dep_fw_namespace_monitor_stats_unique).length
    puts "\nInserted #{inserted} of #{rows.size} dependency_firewall_namespace_monitor_stats rows"
  end
end
