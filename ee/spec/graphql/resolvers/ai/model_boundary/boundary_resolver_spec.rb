# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::Ai::ModelBoundary::BoundaryResolver, feature_category: :ai_abstraction_layer do
  before do
    stub_feature_flags(model_boundary: true)
  end

  include GraphqlHelpers
  include_context 'with a model boundary catalog'

  let_it_be(:group) { create(:group, :private) }
  let_it_be(:subgroup) { create(:group, :private, parent: group) }
  let_it_be(:subgroup_project) { create(:project, group: subgroup) }
  let_it_be(:owner) { create(:user, owner_of: group) }

  let(:query) do
    <<~GRAPHQL
      query($fullPath: ID, $instance: Boolean) {
        aiModelBoundary(fullPath: $fullPath, instance: $instance) {
          policyVersion
          excludedDeveloperCountries { country setBy }
          blockedFamilies { family setBy }
          blockedProviders { provider setBy }
          blockedModels { baseModel reason setBy }
          models { nodes { baseModel name family developer developerCountry providers cost status rule setBy } }
          summary { allowed total blockedByRule { rule count } }
        }
      }
    GRAPHQL
  end

  def run(variables, user: owner)
    GitlabSchema.execute(query, variables: variables, context: { current_user: user }).to_h
  end

  context 'when nothing is blocked' do
    subject(:boundary) { run({ 'fullPath' => group.full_path }).dig('data', 'aiModelBoundary') }

    it 'reports empty lists, version 0 and every model allowed' do
      expect(boundary).to include(
        'policyVersion' => 0, 'excludedDeveloperCountries' => [], 'blockedFamilies' => [],
        'blockedProviders' => [], 'blockedModels' => [])
      expect(boundary['summary']).to eq('allowed' => 4, 'total' => 4, 'blockedByRule' => [])
      expect(boundary['models']['nodes'].pluck('status')).to all(eq('ALLOWED'))
    end

    it 'does not create a row' do
      expect { boundary }.not_to change { [Ai::ModelBoundary.count, Ai::ModelInstanceBoundary.count] }
    end
  end

  context 'with blocks along the chain' do
    before do
      allow(Ai::Setting).to receive(:for_current_or_default_organization)
        .and_return(Ai::Setting.new(organization: group.organization))
      create(:ai_model_instance_boundary, organization: group.organization, excluded_developer_countries: ['CN'])
      create(:ai_model_boundary, namespace: group, policy_version: 3,
        blocked_models: [{ 'base_model' => 'claude_opus_5', 'reason' => 'cost' }])
      create(:ai_model_boundary, namespace: subgroup, policy_version: 2, blocked_providers: ['Bedrock'])
      create(:ai_model_boundary, project: subgroup_project, policy_version: 1,
        blocked_models: [{ 'base_model' => 'gpt_6_astra', 'reason' => 'no_zdr' }])
    end

    def boundary_of(path)
      run({ 'fullPath' => path }).dig('data', 'aiModelBoundary')
    end

    it 'does not show a block set below the level' do
      boundary = boundary_of(subgroup.full_path)

      expect(boundary['policyVersion']).to eq(2)
      expect(boundary['blockedModels'].pluck('baseModel')).to eq(['claude_opus_5'])
    end

    context 'on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: true)
      end

      it 'starts the chain at the root group, so the saved instance blocks have no effect' do
        boundary = boundary_of(subgroup_project.full_path)

        expect(boundary['excludedDeveloperCountries']).to be_empty
        expect(boundary['models']['nodes'].pluck('setBy').compact.uniq)
          .to contain_exactly(group.full_path, subgroup_project.full_path)
      end
    end
  end
end
