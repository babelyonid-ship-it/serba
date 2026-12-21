# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying the Software Factory state of an AI catalog item consumer',
  :with_current_organization, feature_category: :dap_triggers do
  include Ai::Catalog::TestHelpers
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:user) { create(:user, developer_of: group) }
  let_it_be(:factory_project) { create(:project, group: group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:subscription_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  let_it_be(:factory) do
    create(:ai_catalog_software_factory, :restricted, project: factory_project,
      versions: [build(:ai_catalog_software_factory_version, :released, version: '1.0.0', item: nil)])
  end

  let_it_be(:newer_version) do
    create(:ai_catalog_software_factory_version, :released, version: '1.1.0', item: Ai::Catalog::Item.find(factory.id))
  end

  let_it_be_with_reload(:consumer) do
    create(:ai_catalog_item_consumer, project: project, item: factory, pinned_version_prefix: '1.0.0')
  end

  let(:current_user) { user }
  let(:fields) { 'id softwareFactory { newerVersionAvailable }' }
  let(:args) { { projectId: project.to_global_id } }
  let(:query) { "{ #{query_nodes('aiCatalogConfiguredItems', fields, args: args)} }" }
  let(:nodes) { graphql_data_at(:ai_catalog_configured_items, :nodes) }
  let(:software_factory) { nodes.first['softwareFactory'] }

  before do
    enable_ai_catalog
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
    stub_ee_application_setting(duo_features_enabled: true)
  end

  def post_query
    post_graphql(query, current_user: current_user)

    expect_graphql_errors_to_be_empty
  end

  context 'when the project is pinned to an older version' do
    it 'returns that a newer version is available' do
      post_query

      expect(software_factory).to eq('newerVersionAvailable' => true)
    end
  end

  context 'when the project is pinned to the latest released version' do
    before do
      consumer.update!(pinned_version_prefix: '1.1.0')
    end

    it 'returns that no newer version is available' do
      post_query

      expect(software_factory).to eq('newerVersionAvailable' => false)
    end
  end

  context 'when only a draft is newer than the pinned version' do
    before do
      consumer.update!(pinned_version_prefix: '1.1.0')
      create(:ai_catalog_software_factory_version, :draft, version: '1.2.0', item: Ai::Catalog::Item.find(factory.id))
    end

    it 'returns that no newer version is available' do
      post_query

      expect(software_factory).to eq('newerVersionAvailable' => false)
    end
  end

  context 'when the item has no released version' do
    before do
      Ai::Catalog::Item.find(factory.id).update!(latest_released_version: nil)
      factory.versions.update_all(release_date: nil)
    end

    it 'returns that no newer version is available' do
      post_query

      expect(software_factory).to eq('newerVersionAvailable' => false)
    end
  end

  context 'when the pin matches no version' do
    before do
      consumer.update_column(:pinned_version_prefix, '9.9.9')
    end

    it 'returns that a newer version is available' do
      post_query

      expect(software_factory).to eq('newerVersionAvailable' => true)
    end
  end

  describe 'definition update state' do
    let(:fields) { 'id softwareFactory { definitionUpdateAvailable mustUpdate }' }
    let(:definition) { instance_double(Gitlab::Ai::DapFactory::Definition, version: 3, minimum_version: 2) }

    before do
      allow(Gitlab::Ai::DapFactory::Definition).to receive(:current).and_return(definition)
    end

    def create_managed_trigger(key, version)
      create(:ai_flow_trigger, project: project, factory_consumer: consumer, factory_key: key,
        factory_definition_version: version)
    end

    context 'when the Software Factory has no triggers' do
      it 'returns that no update is available or needed' do
        post_query

        expect(software_factory).to eq('definitionUpdateAvailable' => false, 'mustUpdate' => false)
      end
    end

    context 'when the triggers were built from the current definition version' do
      before do
        create_managed_trigger('build', 3)
      end

      it 'returns that no update is available or needed' do
        post_query

        expect(software_factory).to eq('definitionUpdateAvailable' => false, 'mustUpdate' => false)
      end
    end

    context 'when the triggers were built from an older version at or above the minimum version' do
      before do
        create_managed_trigger('build', 2)
      end

      it 'returns that an update is available but not needed' do
        post_query

        expect(software_factory).to eq('definitionUpdateAvailable' => true, 'mustUpdate' => false)
      end
    end

    context 'when the triggers were built from a version below the minimum version' do
      before do
        create_managed_trigger('build', 1)
      end

      it 'returns that the project must update' do
        post_query

        expect(software_factory).to eq('definitionUpdateAvailable' => true, 'mustUpdate' => true)
      end
    end

    context 'when the triggers were built from different versions' do
      before do
        create_managed_trigger('triage', 3)
        create_managed_trigger('build', 1)
      end

      it 'compares the oldest version' do
        post_query

        expect(software_factory).to eq('definitionUpdateAvailable' => true, 'mustUpdate' => true)
      end
    end
  end

  context 'when the consumer is in the project that manages the Software Factory' do
    let_it_be(:managing_consumer) { create(:ai_catalog_item_consumer, project: factory_project, item: factory) }

    let(:args) { { projectId: factory_project.to_global_id } }

    it 'returns that no newer version is available' do
      post_query

      expect(nodes).to contain_exactly(
        a_graphql_entity_for(managing_consumer, 'softwareFactory' => { 'newerVersionAvailable' => false })
      )
    end
  end

  describe 'lastTriggersBuild', :use_clean_rails_memory_store_caching do
    let(:fields) do
      'id softwareFactory { lastTriggersBuild { status version finishedAt retrying message ' \
        'failures { key stage reason message triggerPaused } } }'
    end

    let(:last_triggers_build) { software_factory['lastTriggersBuild'] }
    let(:finished_at) { Time.zone.parse('2026-12-15T10:00:00Z') }

    def save_result(**attributes)
      Ai::DapFactory::ReconcileResult.new(version: '1.0.0', finished_at: finished_at, **attributes)
        .save(consumer) # rubocop:disable Rails/SaveBang -- not an ActiveRecord save
    end

    it 'returns null when no triggers build outcome is kept' do
      post_query

      expect(last_triggers_build).to be_nil
    end

    it 'returns a triggers build that applied every trigger' do
      save_result(status: 'applied')

      post_query

      expect(last_triggers_build).to eq('status' => 'APPLIED', 'version' => '1.0.0',
        'finishedAt' => finished_at.iso8601, 'retrying' => false, 'message' => nil,
        'failures' => [])
    end

    it 'returns the triggers a partial triggers build could not build' do
      save_result(status: 'partial', retrying: true, failures: [
        { 'factory_key' => 'relay', 'stage' => nil, 'message' => nil, 'reason' => 'flow_not_enabled',
          'trigger_paused' => true, 'flow' => 'relay' },
        { 'factory_key' => 'build', 'stage' => 'build', 'message' => 'Duo Workflow Service is unavailable',
          'reason' => 'service_unavailable', 'trigger_paused' => false }
      ])

      post_query

      expect(last_triggers_build).to include('status' => 'PARTIAL', 'retrying' => true, 'message' => nil)
      expect(last_triggers_build['failures']).to contain_exactly(
        { 'key' => 'relay', 'stage' => nil, 'reason' => 'flow_not_enabled', 'triggerPaused' => true,
          'message' => format(s_('DapSoftwareFactory|%{flow} cannot run in this project.'),
            flow: 'relay') },
        { 'key' => 'build', 'stage' => 'build', 'reason' => 'service_unavailable', 'triggerPaused' => false,
          'message' => 'Duo Workflow Service is unavailable' }
      )
    end

    context 'when the triggers build failed' do
      let(:current_user) { create(:user, developer_of: group, preferred_language: 'fr') }

      it 'returns why it stopped, worded in the locale of the user' do
        save_result(status: 'failed', reason: 'forbidden')
        allow(Types::Ai::DapFactory::TriggersBuildType::ERROR_MESSAGES['forbidden']).to receive(:call)
          .and_wrap_original { |original| "#{Gitlab::I18n.locale}: #{original.call}" }
        message = Gitlab::I18n.with_locale(:fr) do
          s_('DapSoftwareFactory|The user cannot manage flow triggers. No triggers were changed.')
        end

        post_query

        expect(last_triggers_build).to include('status' => 'FAILED', 'message' => "fr: #{message}")
      end
    end

    it 'returns null when the Software Factory is disabled' do
      save_result(status: 'applied')
      consumer.update!(enabled: false)

      post_query

      expect(last_triggers_build).to be_nil
    end
  end

  context 'when the item is not a Software Factory' do
    before_all do
      agent = create(:ai_catalog_agent, :public, :with_released_version, project: factory_project)
      consumer.update!(item: agent)
    end

    it 'returns null' do
      post_query

      expect(software_factory).to be_nil
    end
  end

  context 'when the consumer is a group consumer' do
    let_it_be(:group_consumer) { create(:ai_catalog_item_consumer, group: group, project: nil, item: factory) }

    let(:args) { { groupId: group.to_global_id } }

    it 'returns null' do
      post_query

      expect(nodes).to contain_exactly(a_graphql_entity_for(group_consumer, 'softwareFactory' => nil))
    end

    context 'when authenticating with a granular token' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(group),
          permissions: [:read_ai_catalog_item_consumer])
      end

      it 'returns null without errors' do
        post_graphql(query, current_user: user, token: { personal_access_token: pat })

        expect_graphql_errors_to_be_empty
        expect(nodes).to contain_exactly(a_graphql_entity_for(group_consumer, 'softwareFactory' => nil))
      end
    end
  end

  context 'when the user cannot read the Software Factory configuration' do
    let(:current_user) { create(:user, reporter_of: group) }

    it 'returns null' do
      post_query

      expect(nodes).to contain_exactly(a_graphql_entity_for(consumer, 'softwareFactory' => nil))
    end
  end

  context 'when authenticating with a granular token' do
    let(:request) { post_graphql(query, current_user: user, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      [:read_ai_catalog_item_consumer, :read_ai_catalog_software_factory] do
      let(:boundary_object) { project }
    end

    context 'when the token grants both permissions on the project' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project),
          permissions: [:read_ai_catalog_item_consumer, :read_ai_catalog_software_factory])
      end

      it 'returns the Software Factory state' do
        request

        expect_graphql_errors_to_be_empty
        expect(software_factory).to eq('newerVersionAvailable' => true)
      end
    end

    it_behaves_like 'denying a granular token that only authorizes the parent of a field',
      :read_ai_catalog_item_consumer do
      let(:boundary_object) { project }
      let(:parent_data_path) { [:ai_catalog_configured_items, :nodes, 0, :id] }
      let(:field_data_path) { [:ai_catalog_configured_items, :nodes, 0, :software_factory] }
    end
  end

  describe 'N+1 queries' do
    let(:software_factory_fields) { 'softwareFactory { newerVersionAvailable definitionUpdateAvailable mustUpdate }' }

    def consumers_query(consumers, fields)
      selections = consumers.each_with_index.map do |consumer, index|
        <<~GRAPHQL
          project#{index}: project(fullPath: "#{consumer.project.full_path}") {
            aiCatalogItemConsumerForItem(id: "#{consumer.item.to_global_id}") { #{fields} }
          }
        GRAPHQL
      end

      "{ #{selections.join("\n")} }"
    end

    def create_consumer
      item_project = create(:project, group: group)
      item = create(:ai_catalog_software_factory, :restricted, project: item_project,
        versions: [build(:ai_catalog_software_factory_version, :released, version: '1.0.0', item: nil)])
      create(:ai_catalog_software_factory_version, :released, version: '1.1.0', item: item)

      consumer = create(:ai_catalog_item_consumer, project: create(:project, group: group), item: item.reload,
        pinned_version_prefix: '1.0.0')
      create(:ai_flow_trigger, project: consumer.project, factory_consumer: consumer, factory_key: 'build',
        factory_definition_version: 1)

      consumer
    end

    # @note Each request uses a fresh user, so request-scoped caches such as the policy cache
    #   do not hide per-row queries.
    def query_count(consumers, fields)
      query = consumers_query(consumers, fields)
      current_user = create(:user, developer_of: group)

      ActiveRecord::QueryRecorder.new(skip_cached: false) { post_graphql(query, current_user: current_user) }.count
    end

    # @note Resolving the projects of the query runs per-project queries of its own, so this
    #   counts only the queries that selecting the field adds.
    def field_query_count(consumers)
      query_count(consumers, "id #{software_factory_fields}") - query_count(consumers, 'id')
    end

    it 'does not grow the query count with the number of consumers' do
      allow(Gitlab::Ai::DapFactory::Definition).to receive(:current)
        .and_return(instance_double(Gitlab::Ai::DapFactory::Definition, version: 3, minimum_version: 2))
      consumers = [create_consumer]
      post_graphql(consumers_query(consumers, software_factory_fields), current_user: user)
      control = field_query_count(consumers)

      consumers += Array.new(2) { create_consumer }

      expect(field_query_count(consumers)).to be <= control

      post_graphql(consumers_query(consumers, software_factory_fields), current_user: user)

      expect_graphql_errors_to_be_empty
      expect(graphql_data.values).to all(
        match('aiCatalogItemConsumerForItem' => a_hash_including(
          'softwareFactory' => {
            'newerVersionAvailable' => true, 'definitionUpdateAvailable' => true, 'mustUpdate' => true
          }
        ))
      )
    end
  end
end
