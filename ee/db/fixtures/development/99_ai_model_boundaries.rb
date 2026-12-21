# frozen_string_literal: true

# Seeds a model boundary at the instance, on a top-level group and on a project.
#
#   FILTER=99_ai_model_boundaries bundle exec rake db:seed_fu

Gitlab::Seeder.quiet do
  levels = {
    Ai::ModelBoundary::INSTANCE_LEVEL => {
      excluded_developer_countries: ['CN'], blocked_families: [], blocked_providers: [], blocked_models: []
    },
    Group.top_level.first => {
      excluded_developer_countries: [], blocked_families: ['Claude'], blocked_providers: [],
      blocked_models: [{ 'base_model' => 'gpt-5', 'reason' => 'cost' }]
    },
    Project.first => {
      excluded_developer_countries: [], blocked_families: [], blocked_providers: ['Bedrock'],
      blocked_models: [{ 'base_model' => 'claude-sonnet-4-5', 'reason' => 'no_zdr' }]
    }
  }

  levels.each do |level, lists|
    next unless level

    boundary = Ai::ModelBoundary.for_level(level)
    raise "Could not seed the model boundary: #{boundary.errors.full_messages.to_sentence}" unless
      boundary.replace_lists(**lists)

    print '.'
  end
end
