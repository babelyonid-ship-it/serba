# frozen_string_literal: true

# Gives db:migrate:multi-version-upgrade a group that restricts OAuth applications, and
# ai_group_allowed_oauth_applications rows that match by application id and by CIMD URL.
# The group is dedicated, so the restriction never reaches groups that developers use.
Gitlab::Seeder.quiet do
  user = Gitlab::DatabaseImporters::AdminOrganizationImporter.seeded_admin
  next warn "\nSkipping ai_group_allowed_oauth_applications seeds: no admin user available" unless user

  organization = Gitlab::DatabaseImporters::AdminOrganizationImporter.seeded_admin_organization
  next warn "\nSkipping ai_group_allowed_oauth_applications seeds: no organization available" unless organization

  group = Group.find_by_full_path('restricted-oauth-applications') ||
    Groups::CreateService.new(
      user, name: 'Restricted OAuth Applications', path: 'restricted-oauth-applications',
      organization_id: organization.id
    ).execute.payload[:group]

  unless group.persisted?
    next warn "\nSkipping ai_group_allowed_oauth_applications seeds: #{group.errors.full_messages.to_sentence}"
  end

  now = Time.current

  oauth_application = Authn::OauthApplication.find_or_create_by!(
    name: 'Allowed OAuth application seed', owner: nil, organization: group.organization
  ) do |application|
    application.redirect_uri = 'https://example.com/oauth/callback'
    application.scopes = 'mcp'
  end

  group.namespace_settings.update!(restrict_oauth_applications: true)
  puts "\nnamespace_settings: group #{group.id} restricts OAuth applications"

  rows = [
    { oauth_application_id: oauth_application.id, cimd_url: nil },
    { oauth_application_id: nil, cimd_url: 'https://client.example.com/oauth/client.json' }
  ].map { |row| row.merge(group_id: group.id, created_at: now, updated_at: now) }

  inserted = Ai::GroupAllowedOauthApplication.insert_all(rows)
  puts "ai_group_allowed_oauth_applications: inserted #{inserted.length} of #{rows.length} row(s)"
end
