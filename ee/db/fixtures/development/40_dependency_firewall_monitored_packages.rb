# frozen_string_literal: true

Gitlab::Seeder.quiet do
  model = Security::DependencyFirewallMonitoredPackage

  packages = [
    { category: 'malicious', identifier: 'pkg:npm/event-stream@3.3.6', severity: nil, events_count: 3 },
    { category: 'vulnerability', identifier: 'pkg:npm/minimist@0.0.8', severity: 'critical', events_count: 2 },
    { category: 'vulnerability', identifier: 'pkg:npm/lodash@4.17.20', severity: nil, events_count: 1 },
    { category: 'license', identifier: 'pkg:npm/left-pad@1.3.0', severity: nil, events_count: 0 }
  ]

  projects = Project.joins(:group).order(:id).limit(3).to_a
  now = Time.current

  rows = projects.flat_map do |project|
    packages.each_with_index.map do |package, index|
      package.merge(
        project_id: project.id,
        namespace_id: project.root_ancestor.id,
        first_seen_at: now - (index + 2).days,
        last_seen_at: now - index.days,
        created_at: now,
        updated_at: now
      )
    end
  end

  if rows.empty?
    puts "\nSkipped dependency_firewall_monitored_packages: no project in a group"
  else
    inserted = model.insert_all(rows, unique_by: :i_dep_fw_monitored_packages_unique).length
    puts "\nInserted #{inserted} of #{rows.size} dependency_firewall_monitored_packages rows"
  end
end
