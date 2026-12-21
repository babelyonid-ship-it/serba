# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.group.orbit.discoveryCard', :saas, feature_category: :knowledge_graph do
  include GraphqlHelpers

  let_it_be(:group) { create(:group, :private) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:member) { create(:user, developer_of: group) }

  let(:shown) { true }
  let(:context) { { variant: 'candidate', experiment: 'orbit_discovery_card', key: 'abc' } }
  let(:card) do
    instance_double(::Analytics::Orbit::DiscoveryCard, show?: shown, experiment_context: (context if shown))
  end

  let(:card_fields) { 'show experimentContext { experiment key variant }' }
  let(:query) do
    graphql_query_for(
      :group, { full_path: group.full_path }, "orbit { discoveryCard(page: PROJECT_OVERVIEW) { #{card_fields} } }"
    )
  end

  before do
    stub_config(knowledge_graph: { 'enabled' => true })
    stub_licensed_features(orbit: true)
    allow(::Analytics::Orbit::DiscoveryCard).to receive(:new).and_return(card)
  end

  context 'as an Owner of the group' do
    it 'decides for the group, the user and the page' do
      post_graphql(query, current_user: owner)

      expect(::Analytics::Orbit::DiscoveryCard).to have_received(:new)
        .with(group: group, user: owner, page: :project_overview)
    end

    context 'when the card is shown' do
      it 'says so and gives the experiment context for the events of the card' do
        post_graphql(query, current_user: owner)

        expect(graphql_data_at(:group, :orbit, :discovery_card)).to eq(
          'show' => true,
          'experimentContext' => { 'experiment' => 'orbit_discovery_card', 'key' => 'abc', 'variant' => 'candidate' }
        )
      end
    end

    context 'with the query of the front end' do
      let(:query) { get_graphql_query_as_string('orbit/graphql/queries/orbit_discovery_card.query.graphql', ee: true) }

      it 'answers it' do
        post_graphql(query, current_user: owner, variables: { fullPath: group.full_path, page: 'PROJECT_OVERVIEW' })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:group, :orbit, :discovery_card, :show)).to be(true)
      end
    end

    context 'when the card is not shown' do
      let(:shown) { false }

      it 'says so and leaves the experiment context out' do
        post_graphql(query, current_user: owner)

        expect(graphql_data_at(:group, :orbit, :discovery_card)).to eq('show' => false, 'experimentContext' => nil)
      end
    end

    context 'when no field of the card is selected' do
      let(:card_fields) { '__typename' }

      it 'does not run the experiment step' do
        post_graphql(query, current_user: owner)

        expect(graphql_data_at(:group, :orbit, :discovery_card)).to eq('__typename' => 'OrbitDiscoveryCard')
        expect(card).not_to have_received(:show?)
      end
    end

    context 'with the card itself', :experiment do
      let(:trial) do
        ::Gitlab::SubscriptionPortal::ProductTrialResponse.new(state: :trial_eligible, credits_remaining: 0.0)
      end

      around do |example|
        travel_to(::Analytics::Orbit::DiscoveryCard::LAST_DAY - 1.day) { example.run }
      end

      before do
        stub_saas_features(gitlab_com_subscriptions: true)
        stub_experiments(orbit_discovery_card: :candidate)
        allow(::Analytics::Orbit::DiscoveryCard).to receive(:new).and_call_original
        allow(::Analytics::Orbit::Trial).to receive(:request_status_for).with(group).and_return(trial)
      end

      it 'shows the card, and records the render once for both fields' do
        post_graphql(query, current_user: owner)

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:group, :orbit, :discovery_card)).to match(
          'show' => true,
          'experimentContext' => a_hash_including('experiment' => 'orbit_discovery_card', 'variant' => 'candidate')
        )
        expect(Gitlab::Tracking).to have_received(:event).with('orbit_discovery_card', :render, any_args).once
      end
    end

    it 'returns null for a subgroup and a project without deciding' do
      subgroup = create(:group, :private, parent: group)
      project = create(:project, :private, group: group)
      query = <<~GRAPHQL
        query {
          group(fullPath: "#{subgroup.full_path}") { orbit { discoveryCard(page: PROJECT_OVERVIEW) { show } } }
          project(fullPath: "#{project.full_path}") { orbit { discoveryCard(page: PROJECT_OVERVIEW) { show } } }
        }
      GRAPHQL

      post_graphql(query, current_user: owner)

      expect(graphql_data_at(:group, :orbit, :discovery_card)).to be_nil
      expect(graphql_data_at(:project, :orbit, :discovery_card)).to be_nil
      expect(::Analytics::Orbit::DiscoveryCard).not_to have_received(:new)
    end

    it 'cannot be asked for more than one group in a request' do
      other_group = create(:group, :private, owners: owner)
      query = <<~GRAPHQL
        query {
          one: group(fullPath: "#{group.full_path}") { orbit { discoveryCard(page: PROJECT_OVERVIEW) { show } } }
          two: group(fullPath: "#{other_group.full_path}") { orbit { discoveryCard(page: PROJECT_OVERVIEW) { show } } }
        }
      GRAPHQL

      post_graphql(query, current_user: owner)

      expect_graphql_errors_to_include(/"discoveryCard" field can be requested only for 1 OrbitNamespace/)
    end
  end

  context 'as a group member below Owner' do
    it 'returns no card without deciding' do
      post_graphql(query, current_user: member)

      expect(graphql_data_at(:group, :orbit, :discovery_card)).to be_nil
      expect(::Analytics::Orbit::DiscoveryCard).not_to have_received(:new)
    end
  end

  context 'as an administrator who is not a member of the group', :enable_admin_mode, :experiment do
    let_it_be(:admin) { create(:admin) }

    around do |example|
      travel_to(::Analytics::Orbit::DiscoveryCard::LAST_DAY - 1.day) { example.run }
    end

    before do
      stub_saas_features(gitlab_com_subscriptions: true)
      stub_experiments(orbit_discovery_card: :candidate)
      allow(::Analytics::Orbit::DiscoveryCard).to receive(:new).and_call_original
      allow(::Analytics::Orbit::Trial).to receive(:request_status_for)
    end

    it 'does not show the card and does not read the trial status' do
      post_graphql(query, current_user: admin)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:group, :orbit, :discovery_card)).to eq('show' => false, 'experimentContext' => nil)
      expect(::Analytics::Orbit::Trial).not_to have_received(:request_status_for)
    end
  end

  describe 'granular token authorization' do
    let_it_be(:public_group) { create(:group, :public) }
    let_it_be(:public_owner) { create(:user, owner_of: public_group) }

    let(:user) { public_owner }
    let(:query) do
      graphql_query_for(
        :group, { full_path: public_group.full_path }, 'orbit { discoveryCard(page: PROJECT_OVERVIEW) { show } }'
      )
    end

    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', :read_orbit_setting,
      additional_boundaries: { user: :read_orbit } do
      let(:boundary_object) { public_group }
    end

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_orbit do
      let(:boundary_object) { :user }
      let(:parent_data_path) { %i[group orbit] }
      let(:field_data_path) { %i[group orbit discovery_card] }
    end
  end
end
