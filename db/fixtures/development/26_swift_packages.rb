# frozen_string_literal: true

# Seeds one Swift package with a few releases so packages_swift_metadata holds
# rows in development. The finder joins that table to resolve a package's releases,
# and run-dev-fixtures checks that a table added in a diff is not left empty.
Gitlab::Seeder.quiet do
  project = Project.not_mass_generated.first

  unless project
    puts "\nSkipping Swift package seed: no project is available"
    next
  end

  name = 'mona.LinkedList'

  3.times do |i|
    version = "1.0.#{i}"

    next if ::Packages::Swift::Package.where(
      project: project, name: name, version: version, package_type: :swift
    ).exists?

    package = ::Packages::Swift::Package.create!(
      project: project,
      creator: project.creator,
      name: name,
      version: version,
      package_type: :swift
    )
    package.create_swift_metadatum!(project: project)

    print '.'
  rescue StandardError => e
    warn "\nError seeding Swift package #{name} #{version}: #{e}"
  end
end
