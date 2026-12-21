# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::ReconcileService, :aggregate_failures, :use_clean_rails_memory_store_caching,
  :clean_gitlab_redis_shared_state, feature_category: :dap_triggers do
  include Ai::Catalog::TestHelpers
  include ExclusiveLeaseHelpers

  let_it_be(:gitlab_org) { create(:group, path: 'gitlab-org') }
  let_it_be(:swf_config_project) { create(:project, group: gitlab_org, path: 'swf-config') }
  let_it_be(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, :small_repo, group: group) }
  let_it_be(:organization) { project.organization }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:subscription_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  let_it_be(:developer_flow) do
    create(:ai_catalog_item, :flow, :public, organization: organization, foundational_flow_reference: 'developer/v1')
  end

  let_it_be(:workplan_flow) do
    create(:ai_catalog_item, :flow, :public, organization: organization, foundational_flow_reference: 'workplan/v1')
  end

  let_it_be(:triage_flow) do
    create(:ai_catalog_item, :flow, :public, organization: organization, project: swf_config_project,
      name: 'Software Factory Triage')
  end

  let_it_be(:relay_flow) do
    create(:ai_catalog_item, :flow, :public, organization: organization, project: swf_config_project,
      name: 'Software Factory Relay')
  end

  # Not frozen: triggers are created with these consumers, which sets their inverse associations.
  let_it_be(:consumers, freeze: false) do
    [developer_flow, workplan_flow, triage_flow, relay_flow].index_with do |item|
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)
    end
  end

  let_it_be_with_refind(:factory_consumer) do
    create(:ai_catalog_item_consumer, :for_software_factory, project: project)
  end

  let(:definition) { Gitlab::Ai::DapFactory::Definition.current }
  let(:current_user) { maintainer }
  let(:issue_type_id) { WorkItems::TypesFramework::Provider.new(project).default_issue_type.persistable_id }
  let(:managed_triggers) { factory_consumer.factory_managed_triggers.reload.index_by(&:factory_key) }
  let(:all_keys) { %w[triage approved_plan plan build review_loop merge_conflict relay] }

  let(:stages) do
    {
      'triage' => { 'enabled' => true },
      'plan' => { 'enabled' => true },
      'build' => { 'enabled' => true, 'mark_merge_requests_ready' => true },
      'review' => { 'enabled' => true }
    }
  end

  let(:file) do
    {
      'schema' => 2, 'name' => 'My factory',
      'status' => {
        'triage' => 'Start', 'plan' => 'Planning breakdown', 'build' => 'In dev', 'review' => 'In review',
        'plan_approved' => 'Ready for development'
      },
      'stages' => stages
    }
  end

  let(:configuration) { parse(file) }

  before_all do
    ['Start', 'Planning breakdown', 'In dev', 'In review', 'Ready for development'].each do |name|
      create(:work_item_custom_status, namespace: group, name: name)
    end
  end

  before do
    stub_ee_application_setting(duo_features_enabled: true, instance_level_ai_beta_features_enabled: true)
    allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    Ai::Setting.for_organization(organization).update!(duo_core_features_enabled: true)
    stub_validate_config_service
  end

  def parse(file)
    result = Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.parse(file.to_yaml)

    result.configuration || raise("Invalid configuration: #{result.errors.map(&:message)}")
  end

  def reconcile(configuration: self.configuration, definition: self.definition, consumer: factory_consumer)
    described_class.new(factory_consumer: consumer, current_user: current_user,
      configuration: configuration, definition: definition).execute
  end

  def definition_with(version:, minimum_version:)
    data = YAML.safe_load_file(File.join(Gitlab::Ai::DapFactory::Definition::DIRECTORY, 'v1.yml'))

    Gitlab::Ai::DapFactory::Definition.new(data.merge('version' => version, 'minimum_version' => minimum_version))
  end

  def create_trigger(description:, consumer: consumers[developer_flow], **attributes)
    attributes[:event_types] ||= [Ai::FlowTrigger::EVENT_TYPES[:work_item]]

    create(:ai_flow_trigger, :for_catalog_consumer, project: project, ai_catalog_item_consumer: consumer,
      description: description, **attributes)
  end

  describe '#initialize' do
    it 'needs a configuration, so that a missing one cannot delete every managed trigger' do
      expect { described_class.new(factory_consumer: factory_consumer, current_user: current_user, configuration: nil) }
        .to raise_error(ArgumentError, /configuration must be/)
    end
  end

  describe 'retrying a partial result' do
    def reconcile_after_create_fails_with(reasons_by_key)
      allow_next_instance_of(Ai::FlowTriggers::CreateService) do |service|
        allow(service).to receive(:execute).and_call_original

        reasons_by_key.each do |key, reason|
          allow(service).to receive(:execute).with(hash_including(factory_key: key))
            .and_return(ServiceResponse.error(message: 'Cannot create', reason: reason))
        end
      end

      reconcile
    end

    it 'is retryable when a trigger failed because Duo Workflow Service was unavailable' do
      expect(reconcile_after_create_fails_with('triage' => :service_unavailable).payload[:retryable]).to be(true)
    end

    it 'is not retryable when every failure needs a change before it can pass' do
      expect(reconcile_after_create_fails_with('triage' => :invalid_config).payload[:retryable]).to be(false)
    end

    it 'is retryable when one failure is transient and another needs a change' do
      result = reconcile_after_create_fails_with('triage' => :service_unavailable, 'plan' => :invalid_config)

      expect(result.payload[:summary]['failed'].pluck('reason')).to match_array(%w[service_unavailable invalid_config])
      expect(result.payload[:retryable]).to be(true)
    end
  end

  describe '#execute' do
    it 'creates the seven managed triggers, keyed by the factory definition, and records its version' do
      result = reconcile

      expect(result).to be_success
      expect(result.payload[:summary]).to include('failed' => [])
      expect(result.payload[:summary]['created']).to match_array(all_keys)
      expect(managed_triggers.values.map(&:factory_consumer_id).uniq).to eq([factory_consumer.id])
      expect(managed_triggers.transform_values(&:factory_stage)).to eq(
        'triage' => 'triage', 'approved_plan' => 'triage', 'plan' => 'plan', 'build' => 'build',
        'review_loop' => 'review', 'merge_conflict' => 'review', 'relay' => 'build'
      )
      expect(Ai::FlowTrigger.not_factory_managed.where(id: managed_triggers.values)).to be_empty
      expect(managed_triggers.values.map(&:factory_definition_version).uniq).to eq([definition.version])
      expect(managed_triggers.values).to all(be_active)
    end

    it 'runs each trigger through the enabled consumer of its flow' do
      reconcile

      expect(managed_triggers.transform_values(&:ai_catalog_item_consumer_id)).to eq(
        'triage' => consumers[triage_flow].id, 'approved_plan' => consumers[triage_flow].id,
        'plan' => consumers[workplan_flow].id, 'build' => consumers[developer_flow].id,
        'review_loop' => consumers[developer_flow].id, 'merge_conflict' => consumers[developer_flow].id,
        'relay' => consumers[relay_flow].id
      )
    end

    it 'saves the triggers with the project values the builder put in' do
      reconcile

      expect(managed_triggers['plan']).to have_attributes(
        status_on_finish: 'Start',
        filter: {
          'work_item' => {
            'match' => 'all',
            'rules' => [
              { 'field' => 'action', 'operator' => 'in', 'value' => ['status_changed'] },
              { 'field' => 'status.name', 'operator' => 'in', 'value' => ['Planning breakdown'] },
              { 'field' => 'work_item_type_id', 'operator' => 'in', 'value' => [issue_type_id] },
              { 'field' => 'software_factory_enabled', 'operator' => 'in', 'value' => [true] }
            ]
          }
        }
      )
      expect(managed_triggers['build']).to have_attributes(status_on_finish: 'In review',
        ready_merge_requests_on_finish: true)
    end

    it 'leaves the triggers alone when they already match' do
      reconcile

      result = reconcile

      expect(result.payload[:summary]).to include('created' => [], 'updated' => [], 'deleted' => [])
      expect(result.payload[:summary]['unchanged']).to match_array(all_keys)
    end

    it 'reads the managed triggers again on each run, when one consumer object is reconciled twice' do
      consumer = Ai::Catalog::ItemConsumer.find(factory_consumer.id)

      reconcile(consumer: consumer)
      result = reconcile(consumer: consumer)

      expect(result).to be_success
      expect(result.payload[:summary]).to include('created' => [], 'updated' => [])
      expect(result.payload[:summary]['unchanged']).to match_array(all_keys)
    end

    it 'restores a managed trigger that was changed by hand' do
      reconcile
      managed_triggers['review_loop'].update!(filter: { 'merge_request' => { 'match' => 'all', 'rules' => [
        { 'field' => 'action', 'operator' => 'in', 'value' => ['requested_changes'] }
      ] } })

      result = reconcile
      restored = factory_consumer.factory_managed_triggers.reload.index_by(&:factory_key)['review_loop']

      expect(result.payload[:summary]).to include('updated' => %w[review_loop])
      expect(restored.filter['merge_request']['rules'].pluck('field')).to eq(%w[action created_by_flow draft])
    end

    it 'deletes the triggers of a Stage that is no longer enabled' do
      reconcile
      stages['review'] = { 'enabled' => false }
      stages['build'] = { 'enabled' => true, 'checkpoint' => true }

      result = reconcile(configuration: parse(file))

      expect(result.payload[:summary]['deleted']).to match_array(%w[review_loop merge_conflict])
      expect(managed_triggers.keys).to match_array(%w[triage approved_plan plan build relay])
    end

    it 'leaves the triggers that no factory manages alone' do
      reconcile
      unmanaged = create_trigger(description: 'My trigger')
      stages['review'] = { 'enabled' => false }
      stages['build'] = { 'enabled' => true, 'checkpoint' => true }

      reconcile(configuration: parse(file))

      expect(unmanaged.reload).to have_attributes(description: 'My trigger', factory_consumer_id: nil)
    end

    it 'deletes the managed triggers when its consumer is deleted' do
      reconcile

      expect { Ai::Catalog::ItemConsumer.where(id: factory_consumer.id).delete_all }
        .to change { project.ai_flow_triggers.count }.by(-7)
    end

    it 'does not overwrite the result that Sync and Publish keep for the project' do
      Ai::DapFactory::SyncResult.new(status: Ai::DapFactory::SyncResult::SYNCED, commit_sha: 'abc',
        synced_at: Time.current).save(project) # rubocop:disable Rails/SaveBang -- SyncResult writes the cache, not a record

      expect { reconcile }.not_to change { Ai::DapFactory::SyncResult.for(project)&.to_h }
    end

    # Today's Sync made these, keyed by factory_stage. Adopting one keeps that factory_stage: today's Sync and the
    # factory_managed scope still read it until #641210, and the dap_software_factory switch in
    # CloudEventsFlowTriggerWorker uses it.
    it 'adopts a trigger that today\'s Sync made, keeps its Stage, and gives it the current rules' do
      old = create_trigger(description: 'Software Factory: review loop', factory_stage: 'review',
        event_types: [Ai::FlowTrigger::EVENT_TYPES[:merge_request]],
        filter: { 'merge_request' => { 'rules' => [{ 'field' => 'action', 'operator' => 'in',
                                                     'value' => ['requested_changes'] }] } })

      result = reconcile

      expect(result.payload[:summary]['adopted']).to eq(%w[review_loop])
      expect(old.reload).to have_attributes(factory_consumer_id: factory_consumer.id, factory_key: 'review_loop',
        factory_stage: 'review', factory_definition_version: definition.version)
      expect(old.filter['merge_request']['rules'].first['value']).to eq(%w[requested_changes pipeline_failed])
      expect(Ai::FlowTrigger.factory_managed).to include(old)
    end

    it 'adopts the triggers that dev-bureau setup-factory made, by their description, and gives them a Stage' do
      conflict = create_trigger(description: 'Software Factory: merge conflict',
        event_types: [Ai::FlowTrigger::EVENT_TYPES[:merge_request_code_conflict]],
        filter: { 'merge_request_code_conflict' => { 'rules' => [] } })

      result = reconcile

      expect(result.payload[:summary]['adopted']).to eq(%w[merge_conflict])
      expect(conflict.reload).to have_attributes(factory_key: 'merge_conflict', factory_stage: 'review',
        factory_consumer_id: factory_consumer.id)
    end

    context 'when several triggers have the same factory description' do
      def create_conflict_trigger(active:)
        create_trigger(description: 'Software Factory: merge conflict', active: active,
          event_types: [Ai::FlowTrigger::EVENT_TYPES[:merge_request_code_conflict]],
          filter: { 'merge_request_code_conflict' => { 'rules' => [] } })
      end

      it 'adopts the active one over an older inactive one, and leaves the inactive one alone' do
        inactive = create_conflict_trigger(active: false)
        active = create_conflict_trigger(active: true)

        result = reconcile

        expect(result.payload[:summary]['adopted']).to eq(%w[merge_conflict])
        expect(active.reload.factory_consumer_id).to eq(factory_consumer.id)
        expect(inactive.reload).to have_attributes(factory_consumer_id: nil, active: false)
      end

      it 'adopts the oldest one when none is active' do
        oldest = create_conflict_trigger(active: false)
        newer = create_conflict_trigger(active: false)

        reconcile

        expect(oldest.reload.factory_consumer_id).to eq(factory_consumer.id)
        expect(newer.reload.factory_consumer_id).to be_nil
      end

      it 'adopts the oldest one when several are active' do
        oldest = create_conflict_trigger(active: true)
        newer = create_conflict_trigger(active: true)

        reconcile

        expect(oldest.reload.factory_consumer_id).to eq(factory_consumer.id)
        expect(newer.reload.factory_consumer_id).to be_nil
      end
    end

    it 'does not adopt a scheduled trigger with a factory description' do
      scheduled = build(:ai_flow_trigger, :for_catalog_consumer, project: project,
        ai_catalog_item_consumer: consumers[developer_flow], description: 'Software Factory: build',
        event_types: [Ai::FlowTrigger::EVENT_TYPES[:scheduled]], filter: {})
      scheduled.save!(validate: false)

      reconcile

      expect(scheduled.reload.factory_consumer_id).to be_nil
      expect(managed_triggers['build']).to be_present
    end

    it 'fails a trigger whose flow is not enabled in the project, and still applies the others' do
      Ai::Catalog::ItemConsumer.find(consumers[relay_flow].id).update!(enabled: false)

      result = reconcile

      expect(result).to be_error
      expect(result.reason).to eq(:partial)
      expect(result.payload[:summary]['failed'])
        .to contain_exactly({ 'factory_key' => 'relay', 'stage' => 'build',
          'message' => 'relay cannot run in this project.', 'reason' => 'flow_not_enabled',
          'trigger_paused' => false, 'flow' => 'relay' })
      expect(result.payload[:summary]['created']).to match_array(all_keys - %w[relay])
      expect(managed_triggers.keys).to match_array(all_keys - %w[relay])
    end

    it 'builds the relay trigger on the Relay of the second project the definition lists' do
      Ai::Catalog::ItemConsumer.find(consumers[relay_flow].id).update!(enabled: false)
      gitlab_com_config = create(:project, group: create(:group, path: 'gitlab-com'), path: 'swf-config')
      gitlab_com_relay = create(:ai_catalog_item, :flow, :public, organization: organization,
        project: gitlab_com_config, name: 'Software Factory Relay')
      gitlab_com_consumer = create(:ai_catalog_item_consumer, :child_item_consumer, project: project,
        item: gitlab_com_relay)

      result = reconcile

      expect(result).to be_success
      expect(managed_triggers.keys).to match_array(all_keys)
      expect(managed_triggers['relay'].ai_catalog_item_consumer_id).to eq(gitlab_com_consumer.id)
    end

    it 'names the flow the project chose when it is not enabled in the project' do
      not_enabled = create(:ai_catalog_item, :flow, :public, organization: organization)
      stages['build']['flow'] = not_enabled.id

      result = reconcile

      expect(result.payload[:summary]['failed']).to contain_exactly({ 'factory_key' => 'build', 'stage' => 'build',
        'message' => "#{not_enabled.id} cannot run in this project.", 'reason' => 'flow_not_enabled',
        'trigger_paused' => false, 'flow' => not_enabled.id.to_s })
    end

    it 'fails every trigger and creates none when no flow of the factory is enabled in the project' do
      Ai::Catalog::ItemConsumer.id_in(consumers.values.map(&:id)).update_all(enabled: false)

      result = reconcile

      expect(result.reason).to eq(:partial)
      expect(result.payload[:summary]['failed'].pluck('factory_key')).to match_array(all_keys)
      expect(project.ai_flow_triggers).to be_empty
    end

    it 'records a trigger that the flow trigger service could not save, with its reason, and applies the others' do
      allow_next_instance_of(Ai::FlowTriggers::CreateService) do |service|
        allow(service).to receive(:execute).and_call_original
        allow(service).to receive(:execute).with(hash_including(factory_key: 'triage'))
          .and_return(ServiceResponse.error(message: 'Filter is invalid', reason: :validation_error))
      end

      result = reconcile

      expect(result.reason).to eq(:partial)
      expect(result.payload[:summary]['failed'])
        .to contain_exactly({ 'factory_key' => 'triage', 'stage' => 'triage', 'message' => 'Filter is invalid',
          'reason' => 'validation_error', 'trigger_paused' => false })
      expect(managed_triggers.keys).to match_array(all_keys - %w[triage])
    end

    it 'records a failure with no reason when the flow trigger service gives none' do
      reconcile
      file['status'].delete('plan_approved')
      allow_next_instance_of(Ai::FlowTriggers::DestroyService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'Could not delete'))
      end

      summary = reconcile(configuration: parse(file)).payload[:summary]

      expect(summary['failed'])
        .to contain_exactly({ 'factory_key' => 'approved_plan', 'stage' => 'triage', 'message' => 'Could not delete',
          'reason' => nil, 'trigger_paused' => false })
      expect(summary['deleted']).to be_empty
    end

    context 'when a Stage cannot be applied and its trigger already exists' do
      before do
        reconcile
      end

      def stub_update(factory_key, reason)
        allow_next_instance_of(Ai::FlowTriggers::UpdateService) do |service|
          allow(service).to receive(:execute).and_call_original
          allow(service).to receive(:execute).with(hash_including(factory_key: factory_key))
            .and_return(ServiceResponse.error(message: 'Cannot update', reason: reason))
        end
      end

      it 'pauses the trigger when its flow is no longer enabled, and turns it back on once the flow is enabled' do
        relay_consumer = Ai::Catalog::ItemConsumer.find(consumers[relay_flow].id)
        relay_consumer.update!(enabled: false)

        summary = reconcile.payload[:summary]

        expect(summary['failed']).to contain_exactly(hash_including('factory_key' => 'relay', 'stage' => 'build',
          'reason' => 'flow_not_enabled', 'trigger_paused' => true))
        expect(managed_triggers['relay']).not_to be_active
        expect(managed_triggers.except('relay').values).to all(be_active)

        relay_consumer.update!(enabled: true)
        summary = reconcile.payload[:summary]

        expect(summary['updated']).to eq(%w[relay])
        expect(managed_triggers['relay'].reload).to be_active
      end

      it 'pauses the trigger when its custom flow config is invalid' do
        stages['build']['mark_merge_requests_ready'] = false
        stub_update('build', :invalid_config)

        summary = reconcile(configuration: parse(file)).payload[:summary]

        expect(summary['failed']).to contain_exactly(hash_including('factory_key' => 'build',
          'reason' => 'invalid_config', 'trigger_paused' => true))
        expect(managed_triggers['build']).not_to be_active
      end

      it 'keeps the trigger running when the trigger itself could not be saved' do
        stages['build']['mark_merge_requests_ready'] = false
        stub_update('build', :validation_error)

        summary = reconcile(configuration: parse(file)).payload[:summary]

        expect(summary['failed']).to contain_exactly(hash_including('factory_key' => 'build',
          'reason' => 'validation_error', 'trigger_paused' => false))
        expect(managed_triggers['build']).to be_active
      end

      it 'keeps the trigger running when the failure may pass on a later run' do
        stages['build']['mark_merge_requests_ready'] = false
        stub_update('build', :service_unavailable)

        summary = reconcile(configuration: parse(file)).payload[:summary]

        expect(summary['failed']).to contain_exactly(hash_including('factory_key' => 'build',
          'reason' => 'service_unavailable', 'trigger_paused' => false))
        expect(managed_triggers['build']).to be_active
      end

      it 'does not update a trigger that is already paused' do
        managed_triggers['relay'].update_column(:active, false)
        Ai::Catalog::ItemConsumer.find(consumers[relay_flow].id).update!(enabled: false)

        expect(Ai::FlowTriggers::UpdateService).not_to receive(:new)

        summary = reconcile.payload[:summary]

        expect(summary['failed']).to contain_exactly(hash_including('factory_key' => 'relay', 'trigger_paused' => true))
      end

      it 'logs a pause that fails, records it, and applies the other triggers' do
        Ai::Catalog::ItemConsumer.find(consumers[relay_flow].id).update!(enabled: false)
        stages['build']['mark_merge_requests_ready'] = false
        allow_next_instances_of(Ai::FlowTriggers::UpdateService, 2) do |service|
          allow(service).to receive(:execute).and_call_original
          allow(service).to receive(:execute).with({ active: false })
            .and_return(ServiceResponse.error(message: 'Cannot pause', reason: :validation_error))
        end

        allow(Gitlab::AppJsonLogger).to receive(:warn)
        expect(Gitlab::AppJsonLogger).to receive(:warn).with(hash_including(
          'message' => 'Software Factory reconciler could not pause a trigger', 'factory_key' => 'relay',
          'error_message' => 'Cannot pause'))

        summary = reconcile(configuration: parse(file)).payload[:summary]

        expect(summary['failed'])
          .to contain_exactly(hash_including('factory_key' => 'relay', 'trigger_paused' => false))
        expect(summary['updated']).to eq(%w[build])
        expect(managed_triggers['relay']).to be_active
      end
    end

    it 'does not pause a trigger that the factory has not adopted yet' do
      old = create_trigger(description: 'Software Factory: merge conflict',
        event_types: [Ai::FlowTrigger::EVENT_TYPES[:merge_request_code_conflict]],
        filter: { 'merge_request_code_conflict' => { 'rules' => [] } })
      allow_next_instance_of(Ai::FlowTriggers::UpdateService) do |service|
        allow(service).to receive(:execute)
          .and_return(ServiceResponse.error(message: 'Invalid config', reason: :invalid_config))
      end

      summary = reconcile.payload[:summary]

      expect(summary['failed']).to contain_exactly(hash_including('factory_key' => 'merge_conflict',
        'reason' => 'invalid_config', 'trigger_paused' => false))
      expect(old.reload).to have_attributes(active: true, factory_consumer_id: nil)
    end

    context 'when the Review Stage runs a flow other than Duo Developer' do
      let_it_be(:review_flow) { create(:ai_catalog_item, :flow, :public, organization: organization) }
      # Not frozen: triggers are created with this consumer, which sets its inverse association.
      let_it_be(:review_consumer, freeze: false) do
        create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: review_flow)
      end

      before do
        stages['review'] = { 'enabled' => true, 'flow' => review_flow.id }
      end

      it 'runs the review loop on requested changes only, because only Duo Developer fixes failed pipelines' do
        result = reconcile

        expect(result).to be_success
        expect(managed_triggers['review_loop'].ai_catalog_item_consumer_id).to eq(review_consumer.id)
        expect(managed_triggers['review_loop'].filter['merge_request']['rules'])
          .to include({ 'field' => 'action', 'operator' => 'in', 'value' => ['requested_changes'] })
        expect(managed_triggers['merge_conflict'].ai_catalog_item_consumer_id).to eq(review_consumer.id)
      end

      it 'leaves the triggers alone on the next run' do
        reconcile

        expect(reconcile.payload[:summary]['unchanged']).to match_array(all_keys)
      end

      it 'keeps the other merge request actions of every trigger' do
        reconcile

        expect(managed_triggers['relay'].filter['merge_request']['rules'])
          .to include({ 'field' => 'action', 'operator' => 'in', 'value' => ['merged'] })
      end
    end

    it 'keeps pipeline_failed in the review loop of Duo Developer' do
      reconcile

      expect(managed_triggers['review_loop'].filter['merge_request']['rules'])
        .to include({ 'field' => 'action', 'operator' => 'in', 'value' => %w[requested_changes pipeline_failed] })
    end

    context 'when the user cannot manage flow triggers' do
      let(:current_user) { developer }

      it 'changes nothing' do
        result = reconcile

        expect(result).to be_error
        expect(result.reason).to eq(:forbidden)
        expect(project.ai_flow_triggers).to be_empty
      end
    end

    context 'when the factory is not enabled' do
      before do
        factory_consumer.update!(enabled: false)
      end

      it 'changes nothing' do
        result = reconcile

        expect(result.reason).to eq(:not_enabled)
        expect(project.ai_flow_triggers).to be_empty
      end
    end

    context 'when the consumer is not a Software Factory' do
      it 'changes nothing' do
        result = reconcile(consumer: consumers[developer_flow])

        expect(result.reason).to eq(:not_enabled)
        expect(project.ai_flow_triggers).to be_empty
      end
    end

    context 'when dap_software_factory is off' do
      before do
        stub_feature_flags(dap_software_factory: false)
      end

      it 'changes nothing' do
        result = reconcile

        expect(result.reason).to eq(:unavailable)
        expect(project.ai_flow_triggers).to be_empty
      end
    end

    it 'does not run while another Sync or Publish holds the lease for the project' do
      stub_exclusive_lease_taken(Ai::DapFactory::WriterLease.key(project), timeout: Ai::DapFactory::WriterLease::LEASE_TTL)

      result = reconcile

      expect(result.reason).to eq(:lease_taken)
      expect(project.ai_flow_triggers).to be_empty
    end
  end

  describe 'definition versions (ADR 008)' do
    let(:state) { Ai::DapFactory::DefinitionState.for(factory_consumer, definition: current) }
    let(:filter_data) do
      { 'action' => 'status_changed', 'status' => { 'name' => 'In dev' }, 'software_factory_enabled' => true }
    end

    def fires?(trigger)
      Ai::FlowTriggers::FilterEvaluator.new(flow_trigger: trigger, hook_scope: :work_item, data: filter_data).allowed?
    end

    before do
      reconcile(definition: definition_with(version: 1, minimum_version: 1))
      allow(Gitlab::Ai::DapFactory::Definition).to receive(:current).and_return(current)
    end

    context 'when the definition has a newer, compatible version' do
      let(:current) { definition_with(version: 2, minimum_version: 1) }

      it 'offers Update, and the triggers keep running' do
        expect(state).to have_attributes(recorded_version: 1, update_available?: true, must_update?: false)
        expect(fires?(managed_triggers['build'])).to be(true)
      end
    end

    context 'when the definition raises its minimum version above the recorded one' do
      let(:current) { definition_with(version: 2, minimum_version: 2) }

      it 'turns the managed triggers off, and says the project must update' do
        expect(state).to have_attributes(recorded_version: 1, update_available?: true, must_update?: true)
        expect(managed_triggers.values.map do |trigger|
          Ai::DapFactory::DefinitionState.new(recorded_version: trigger.factory_definition_version,
            definition: current).must_update?
        end).to all(be(true))
        expect(fires?(managed_triggers['build'])).to be(false)
      end

      it 'leaves unmanaged triggers on' do
        unmanaged = create_trigger(description: 'Mine', filter: managed_triggers['build'].filter)

        expect(fires?(unmanaged)).to be(true)
      end

      it 'turns the triggers back on when Update reconciles with the current definition' do
        result = reconcile(definition: current)

        expect(result.payload[:summary]['updated']).to match_array(all_keys)
        expect(managed_triggers.values.map(&:factory_definition_version).uniq).to eq([2])
        expect(state).to have_attributes(recorded_version: 2, update_available?: false, must_update?: false)
        expect(fires?(managed_triggers['build'])).to be(true)
      end
    end
  end
end
