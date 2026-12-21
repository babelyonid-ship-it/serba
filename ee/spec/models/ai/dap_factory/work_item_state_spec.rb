# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::WorkItemState, feature_category: :dap_triggers do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) do
    create(:project, :custom_repo, group: group,
      files: { Gitlab::Ai::DapFactory::Configuration::PATH => { 'status' => { 'triage' => 'In progress' } }.to_yaml })
  end

  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }
  let_it_be(:planner) { create(:user, planner_of: project) }
  let_it_be(:guest) { create(:user, guest_of: project) }
  let_it_be_with_reload(:work_item) { create(:work_item, :issue, project: project) }

  let(:work_item_event) { [Ai::FlowTrigger::EVENT_TYPES[:work_item]] }
  let(:software_factory_rule) { { 'field' => 'software_factory_enabled', 'operator' => 'in', 'value' => [true] } }

  subject(:state) { described_class.new(work_item) }

  before do
    stub_licensed_features(ai_workflows: true, work_item_status: true)
    stub_ee_application_setting(duo_features_enabled: true)
    allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    # Each member can use the GitLab Duo Agent Platform, so the role decides who can start automations.
    allow(::Ai::UserAuthorizer).to receive(:new).and_call_original
    [developer, reporter, planner].each do |user|
      allow_next_instance_of(::Ai::UserAuthorizer, user) do |authorizer|
        allow(authorizer).to receive(:allowed_to_use?).and_return(true)
      end
    end
  end

  def status_filter(status, *extra_rules)
    {
      'work_item' => {
        'match' => 'all',
        'rules' => [
          { 'field' => 'action', 'operator' => 'in', 'value' => ['status_changed'] },
          { 'field' => 'status.name', 'operator' => 'in', 'value' => [status] },
          *extra_rules
        ]
      }
    }
  end

  def nested_filter(*rules)
    { 'work_item' => { 'match' => 'all', 'rules' => [{ 'type' => 'group', 'match' => 'all', 'rules' => rules }] } }
  end

  def create_automation(filter, **attributes)
    create(:ai_flow_trigger, project: project, event_types: work_item_event, filter: filter, **attributes)
  end

  def set_status(name)
    status_id = WorkItems::Statuses::SystemDefined::Status.find_by_name(name).id
    create(:work_item_current_status, work_item_id: work_item.id, system_defined_status_id: status_id)
    work_item.reload
  end

  describe '#available?' do
    it 'is true for a project work item with the Workplan and status widgets' do
      expect(state).to be_available
    end

    context 'when the dap_software_factory feature flag is disabled' do
      before do
        stub_feature_flags(dap_software_factory: false)
      end

      it { is_expected.not_to be_available }
    end

    context 'when Duo features are disabled for the project' do
      before do
        project.project_setting.update!(duo_features_enabled: false)
      end

      it { is_expected.not_to be_available }
    end

    context 'when the work item type has no status widget' do
      # The work item memoizes its widgets, so read it again after the license changes.
      let(:work_item) { WorkItem.find(super().id) }

      before do
        stub_licensed_features(ai_workflows: true, work_item_status: false)
      end

      it { is_expected.not_to be_available }
    end

    context 'when the work item belongs to a group' do
      let(:work_item) { build(:work_item, :epic, namespace: group) }

      it { is_expected.not_to be_available }
    end
  end

  describe '#starts_automation_on?' do
    before_all do
      create(:ai_flow_trigger, project: project, event_types: [Ai::FlowTrigger::EVENT_TYPES[:work_item]],
        filter: {
          'work_item' => {
            'rules' => [
              { 'field' => 'action', 'operator' => 'in', 'value' => ['status_changed'] },
              { 'field' => 'status.name', 'operator' => 'in', 'value' => ['In progress'] }
            ]
          }
        })
    end

    it 'is true for a status that an active automation starts on' do
      expect(state.starts_automation_on?('In progress')).to be(true)
    end

    it 'is false for another status, and for no status' do
      expect(state.starts_automation_on?('Done')).to be(false)
      expect(state.starts_automation_on?(nil)).to be(false)
    end

    context 'when the automation is inactive' do
      before do
        Ai::FlowTrigger.update_all(active: false)
      end

      it 'is false' do
        expect(state.starts_automation_on?('In progress')).to be(false)
      end
    end

    context 'when the automation starts on other work item types' do
      before do
        create_automation(
          status_filter('Done', { 'field' => 'work_item_type_id', 'operator' => 'in',
                                  'value' => [create(:work_item, :task, project: project).work_item_type_id] }))
      end

      it 'is false' do
        expect(state.starts_automation_on?('Done')).to be(false)
      end
    end

    context 'when the work item belongs to a group' do
      let(:work_item) { build(:work_item, :epic, namespace: group) }

      it 'is false' do
        expect(state.starts_automation_on?('In progress')).to be(false)
      end
    end

    context 'when an automation has no work item filter' do
      before do
        create_automation({})
      end

      it 'does not count it as a stage of the factory' do
        expect(state.starts_automation_on?('Done')).to be(false)
      end
    end

    it 'loads the automations once' do
      state.starts_automation_on?('In progress')

      expect { state.starts_automation_on?('Done') }.not_to exceed_query_limit(0)
    end
  end

  describe '#in_factory?' do
    let_it_be(:status_automation) do
      create(:ai_flow_trigger, project: project, event_types: [Ai::FlowTrigger::EVENT_TYPES[:work_item]],
        filter: {
          'work_item' => {
            'rules' => [
              { 'field' => 'status.name', 'operator' => 'in', 'value' => ['In progress'] }
            ]
          }
        })
    end

    context 'when AI planning is enabled' do
      before do
        WorkItems::AgentPlan.enable_ai_planning_for(work_item)
      end

      it 'is true when an active automation starts on the current status' do
        set_status('In progress')

        expect(state).to be_in_factory
      end

      it 'is false when no active automation starts on the current status' do
        expect(state).not_to be_in_factory
      end

      context 'when an automation for a status ran on the work item' do
        before do
          create(:duo_workflows_workflow, project: project, user: developer, issue_id: work_item.id,
            trigger_flow_trigger: status_automation, trigger_event_type: :work_item)
        end

        it 'is true on a status that starts no automation, such as review' do
          expect(state.starts_automation_on?(work_item.status_with_fallback.name)).to be(false)
          expect(state).to be_in_factory
        end

        it 'is false when the work item is closed' do
          work_item.close!

          expect(state).not_to be_in_factory
        end
      end

      context 'when an automation with the status rule in a nested rule group ran on the work item' do
        before do
          nested_automation = create_automation(
            nested_filter({ 'field' => 'status.name', 'operator' => 'in', 'value' => ['Done'] }))
          create(:duo_workflows_workflow, project: project, user: developer, issue_id: work_item.id,
            trigger_flow_trigger: nested_automation, trigger_event_type: :work_item)
        end

        it 'is true' do
          expect(state).to be_in_factory
        end
      end

      context 'when only a session without an automation ran on the work item' do
        before do
          create(:duo_workflows_workflow, project: project, user: developer, issue_id: work_item.id)
        end

        it 'is false' do
          expect(state).not_to be_in_factory
        end
      end

      context 'when only an automation without a status rule ran on the work item' do
        before do
          created_automation = create_automation(
            { 'work_item' => { 'rules' => [{ 'field' => 'action', 'operator' => 'in', 'value' => ['created'] }] } })
          create(:duo_workflows_workflow, project: project, user: developer, issue_id: work_item.id,
            trigger_flow_trigger: created_automation, trigger_event_type: :work_item)
        end

        it 'is false' do
          expect(state).not_to be_in_factory
        end
      end
    end

    context 'when AI planning is not enabled' do
      it 'is false on a status that an active automation starts on' do
        set_status('In progress')

        expect(state).not_to be_in_factory
      end
    end

    context 'when the work item type has no status widget' do
      # The work item memoizes its widgets, so read it again after the license changes.
      let(:work_item) { WorkItem.find(super().id) }

      before do
        stub_licensed_features(ai_workflows: true, work_item_status: false)
        WorkItems::AgentPlan.enable_ai_planning_for(work_item)
      end

      it 'is false' do
        expect(work_item).to be_ai_planning_enabled
        expect(state).not_to be_in_factory
      end
    end
  end

  describe '#stages' do
    let(:file_content) do
      { 'status' => { 'triage' => 'To do', 'plan' => 'In progress', 'build' => 'In progress', 'ship' => 'Done',
                      'complete' => 'Done' } }.to_yaml
    end

    let!(:status_automation) { create_automation(status_filter('In progress')) }

    before do
      validation = Gitlab::Ai::DapFactory::Validator.new(content: file_content, project: project).execute
      allow_next_instance_of(Ai::DapFactory::ConfigurationFile, project) do |file|
        allow(file).to receive(:sync_validation).and_return(validation)
      end
      WorkItems::AgentPlan.enable_ai_planning_for(work_item)
    end

    def create_workplan_workflow(*traits)
      create(:duo_workflows_workflow, *traits, project: project, user: developer, issue_id: work_item.id,
        workflow_definition: 'workplan/v1')
    end

    def add_workplan_content
      work_item.reload.agent_plan.update!(content: 'A plan')
      work_item.reload
    end

    it 'is empty when the work item is not in the factory' do
      set_status('Done')

      expect(state.stages).to eq([])
    end

    it 'is empty when AI planning is not enabled' do
      WorkItems::AgentPlan.where(work_item_id: work_item.id).update_all(ai_planning_enabled: false)
      set_status('In progress')

      expect(state.stages).to eq([])
    end

    context 'when stages share the current status' do
      before do
        set_status('In progress')
      end

      it 'returns all their keys, in stage order' do
        expect(state.stages).to eq(%w[plan build])
      end
    end

    context 'when the status of the work item is spelled differently from the file' do
      let(:file_content) { { 'status' => { 'triage' => 'To do', 'plan' => ' in PROGRESS ' } }.to_yaml }

      before do
        set_status('In progress')
      end

      it 'ignores case and surrounding whitespace' do
        expect(state.stages).to eq(['plan'])
      end
    end

    context 'when the work item has the triage status' do
      before do
        create_automation(status_filter('To do'))
        set_status('To do')
      end

      it 'returns triage without a Workplan' do
        expect(state.stages).to eq(['triage'])
      end

      it 'returns triage when the work item has no Workplan widget' do
        allow(work_item).to receive(:get_widget).and_call_original
        allow(work_item).to receive(:get_widget).with(:agent_plan).and_return(nil)

        expect(state.stages).to eq(['triage'])
      end

      context 'with a Workplan' do
        before do
          add_workplan_content
        end

        it 'returns plan when no generation ran' do
          expect(state.stages).to eq(['plan'])
        end

        %i[finished failed stopped].each do |trait|
          it "returns plan when the generation is #{trait}" do
            create_workplan_workflow(trait)

            expect(state.stages).to eq(['plan'])
          end
        end

        %i[running input_required plan_approval_required].each do |trait|
          it "returns triage while the generation is #{trait}" do
            create_workplan_workflow(trait)

            expect(state.stages).to eq(['triage'])
          end
        end
      end

      context 'when triage shares its status with another stage' do
        let(:file_content) { { 'status' => { 'triage' => 'To do', 'plan' => 'To do' } }.to_yaml }

        it 'does not apply the Workplan rule' do
          add_workplan_content

          expect(state.stages).to eq(%w[triage plan])
        end
      end
    end

    context 'when the work item is closed in the Ship status' do
      before do
        create(:duo_workflows_workflow, project: project, user: developer, issue_id: work_item.id,
          trigger_flow_trigger: status_automation, trigger_event_type: :work_item)
        set_status('Done')
        work_item.close!
      end

      it 'returns ship, while in_factory? is false', :aggregate_failures do
        expect(state.stages).to eq(['ship'])
        expect(state).not_to be_in_factory
      end
    end

    context 'when the file is invalid, as after a status was renamed or deleted' do
      let(:file_content) { { 'status' => { 'triage' => 'No such status' } }.to_yaml }

      before do
        set_status('In progress')
      end

      it 'is empty, and logs nothing' do
        expect(Gitlab::AppJsonLogger).not_to receive(:warn)

        expect(state.stages).to eq([])
      end
    end

    context 'with an enabled Software Factory' do
      let(:definition) do
        stage = { 'enabled' => true, 'manual' => false, 'checkpoint' => false, 'mark_merge_requests_ready' => false }
        { 'schema' => 2, 'name' => 'My factory', 'status' => { 'triage' => 'to do', 'build' => 'In progress' },
          'stages' => { 'triage' => stage, 'build' => stage }, 'system' => { 'definition_version' => 1 },
          'yaml_definition' => "schema: 2\nname: My factory\n" }
      end

      before do
        item = create(:ai_catalog_software_factory, :restricted, project: project,
          versions: build_list(:ai_catalog_software_factory_version, 1, :released, item: nil, version: '1.0.0',
            definition: definition))
        create(:ai_catalog_item_consumer, project: project, item: item)
      end

      it 'reads the version, not the file' do
        set_status('In progress')

        expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)
        expect(state.stages).to eq(['build'])
      end

      context 'when the status was renamed after the setup' do
        let(:definition) { super().merge('status' => { 'triage' => 'Renamed', 'build' => 'Renamed too' }) }

        before do
          set_status('In progress')
        end

        it 'keeps the old name, so no stage matches' do
          expect(state.stages).to eq([])
        end
      end
    end
  end

  describe '#send_refusal' do
    before do
      create_automation(status_filter('In progress'))
    end

    it 'is nil for a send that passes all checks' do
      expect(state.send_refusal(developer)).to be_nil
    end

    it 'refuses a send by a user who can set the status but cannot start automations' do
      [planner, reporter].each do |user|
        expect(Ability.allowed?(user, :set_work_item_metadata, work_item)).to be(true)
        expect(state.send_refusal(user).reason).to eq(:forbidden)
      end
    end

    context 'when a Developer cannot use the GitLab Duo Agent Platform' do
      before do
        allow_next_instance_of(::Ai::UserAuthorizer, developer) do |authorizer|
          allow(authorizer).to receive(:allowed_to_use?).and_return(false)
        end
      end

      it 'refuses the send' do
        expect(state.send_refusal(developer).reason).to eq(:forbidden)
      end
    end

    context 'when a flow without chaining sends the work item', :request_store do
      let_it_be(:service_account) { create(:composite_identity_service_account_for_project, project: project) }

      before do
        stub_feature_flags(ai_flow_trigger_chaining: false)
        ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, developer, context: :authentication)
      end

      it 'refuses the send' do
        expect(state.send_refusal(service_account).reason).to eq(:flow_without_chaining)
      end

      it 'checks the permission of the human, not of the service account' do
        stub_ability(service_account, project, create_duo_workflow_for_ci: false)

        expect(state.send_refusal(service_account).reason).to eq(:flow_without_chaining)
      end
    end

    context 'when a flow sends the work item for a user who cannot start automations', :request_store do
      let_it_be(:service_account) { create(:composite_identity_service_account_for_project, project: project) }

      before do
        ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, reporter, context: :authentication)
      end

      it 'refuses the send' do
        expect(Ability.allowed?(service_account, :set_work_item_metadata, work_item)).to be(true)
        expect(state.send_refusal(service_account).reason).to eq(:forbidden)
      end
    end

    context 'when the factory file has an error in a stage other than triage' do
      let_it_be(:project) do
        create(:project, :custom_repo, group: group, files: { Gitlab::Ai::DapFactory::Configuration::PATH =>
          { 'status' => { 'triage' => 'In progress', 'build' => 'No such status' } }.to_yaml })
      end

      let_it_be(:developer) { create(:user, developer_of: project) }
      let_it_be_with_reload(:work_item) { create(:work_item, :issue, project: project) }

      it 'refuses the send with an invalid_file error, not a not_set_up error' do
        refusal = state.send_refusal(developer)

        expect(refusal.reason).to eq(:invalid_file)
        expect(refusal.message).to include(Gitlab::Ai::DapFactory::Configuration::PATH)
      end
    end

    context 'when the factory file uses a newer schema' do
      let_it_be(:project) do
        create(:project, :custom_repo, group: group, files: { Gitlab::Ai::DapFactory::Configuration::PATH =>
          { 'schema' => 2, 'status' => { 'triage' => 'In progress' } }.to_yaml })
      end

      let_it_be(:developer) { create(:user, developer_of: project) }
      let_it_be_with_reload(:work_item) { create(:work_item, :issue, project: project) }

      it 'refuses the send and asks to enable the Software Factory', :aggregate_failures do
        refusal = state.send_refusal(developer)

        expect(refusal.reason).to eq(:invalid_file)
        expect(refusal.message).to include('Enable the Software Factory')
      end

      context 'when ai_catalog_dap_factories is disabled' do
        before do
          stub_feature_flags(ai_catalog_dap_factories: false)
        end

        it 'asks to fix the file' do
          expect(state.send_refusal(developer).message).to include(Gitlab::Ai::DapFactory::Configuration::PATH)
        end
      end
    end

    # The validator reads the statuses too, so the file is read before the stub.
    context 'when the status finder does not find the triage status' do
      before do
        state.triage_status

        allow_next_instance_of(WorkItems::Statuses::Finder) do |finder|
          allow(finder).to receive(:find_single_status).and_return(nil)
        end
      end

      it 'refuses the send' do
        expect(state.send_refusal(developer).reason).to eq(:invalid_status)
      end
    end

    context 'when the work item type has no status lifecycle in the namespace' do
      before do
        state.triage_status

        allow(work_item.work_item_type).to receive(:status_lifecycle_for).and_return(nil)
      end

      it 'refuses the send' do
        expect(state.send_refusal(developer).reason).to eq(:invalid_status)
      end
    end
  end

  context 'with an enabled Software Factory' do
    let_it_be(:project) do
      create(:project, :custom_repo, group: group, files: { Gitlab::Ai::DapFactory::Configuration::PATH =>
        { 'schema' => 2, 'status' => { 'triage' => 'In progress' } }.to_yaml })
    end

    let_it_be(:developer) { create(:user, developer_of: project) }
    let_it_be_with_reload(:work_item) { create(:work_item, :issue, project: project) }

    let(:triage) { {} }

    let(:consumer_enabled) { true }
    let(:version_triage_status) { 'In progress' }

    before do
      item = create(:ai_catalog_software_factory, :restricted, project: project,
        versions: build_list(:ai_catalog_software_factory_version, 1, :released, item: nil, version: '1.0.0',
          triage: triage, triage_status: version_triage_status))
      create(:ai_catalog_item_consumer, project: project, item: item, enabled: consumer_enabled)
      create_automation(status_filter('In progress'))
    end

    it 'reads the triage status of the factory version, not the file', :aggregate_failures do
      expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)

      expect(state.triage_status).to eq('In progress')
      expect(state.send_refusal(developer)).to be_nil
    end

    context 'when the version spells the triage status differently from the project' do
      let(:version_triage_status) { 'in PROGRESS' }

      it 'uses the spelling of the project' do
        expect(state.triage_status).to eq('In progress')
      end
    end

    context 'when the triage status of the version is not a status of the project' do
      let(:version_triage_status) { 'No such status' }

      it 'refuses the send', :aggregate_failures do
        expect(state.triage_status).to eq('No such status')
        expect(state.send_refusal(developer).reason).to eq(:invalid_status)
      end
    end

    context 'when Triage is not enabled' do
      let(:triage) { { 'enabled' => false } }

      it 'refuses the send with the factory message', :aggregate_failures do
        refusal = state.send_refusal(developer)

        expect(refusal.reason).to eq(:not_set_up)
        expect(refusal.message).to include('Turn on the Triage stage')
      end
    end

    context 'when the consumer is pinned to a version that is not the latest' do
      before do
        item = Ai::Catalog::Item.find_by(project: project)
        create(:ai_catalog_software_factory_version, :released, item: item, version: '2.0.0',
          triage: triage, triage_status: 'Done')
        Ai::Catalog::ItemConsumer.find_by(project: project).update_column(:pinned_version_prefix, '1.0.0')
      end

      it 'reads the triage status of the pinned version' do
        expect(state.triage_status).to eq('In progress')
      end
    end

    context 'when the pinned factory version does not exist' do
      before do
        Ai::Catalog::ItemConsumer.find_by(project: project).update_column(:pinned_version_prefix, '9.9.9')
        allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
      end

      it 'refuses the send without reading the file', :aggregate_failures do
        expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)
        expect(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
          .with(instance_of(StandardError), hash_including(pinned_version_prefix: '9.9.9'))

        expect(state.send_refusal(developer).reason).to eq(:invalid_factory)
        expect(state.triage_status).to be_nil
      end
    end

    context 'when the factory is not enabled in the project' do
      let(:consumer_enabled) { false }

      it 'reads the file' do
        expect(state.send_refusal(developer).reason).to eq(:invalid_file)
      end
    end

    context 'when ai_catalog_dap_factories is disabled' do
      before do
        stub_feature_flags(ai_catalog_dap_factories: false)
      end

      it 'reads the file' do
        expect(state.send_refusal(developer).reason).to eq(:invalid_file)
      end
    end
  end

  describe '#sendable_by?' do
    context 'when the project has an active automation with the software_factory_enabled rule' do
      before_all do
        create(:ai_flow_trigger, project: project, event_types: [Ai::FlowTrigger::EVENT_TYPES[:work_item]],
          filter: {
            'work_item' => {
              'rules' => [
                { 'field' => 'status.name', 'operator' => 'in', 'value' => ['In progress'] },
                { 'field' => 'software_factory_enabled', 'operator' => 'in', 'value' => [true] }
              ]
            }
          })
      end

      it 'is true for a user who can update the work item and set its status' do
        expect(state.sendable_by?(developer)).to be(true)
      end

      it 'is false for a user who cannot set the status' do
        expect(state.sendable_by?(guest)).to be(false)
        expect(state.sendable_by?(nil)).to be(false)
      end

      it 'is false for a user who can set the status but cannot start automations' do
        expect(state.sendable_by?(reporter)).to be(false)
      end

      it 'is false when a Workplan turned on AI planning and the work item is in the factory' do
        WorkItems::AgentPlan.enable_ai_planning_for(work_item)
        set_status('In progress')

        expect(state.sendable_by?(developer)).to be(false)
      end

      it 'is true when a Workplan turned on AI planning but the work item is not in the factory' do
        WorkItems::AgentPlan.enable_ai_planning_for(work_item)

        expect(state.sendable_by?(developer)).to be(true)
      end

      it 'is false for a closed work item' do
        work_item.close!

        expect(state.sendable_by?(developer)).to be(false)
      end

      it 'is false when the work item already has the triage status' do
        set_status('In progress')

        expect(state.sendable_by?(developer)).to be(false)
      end

      it 'reads the file once for a send that passes the cheap checks' do
        expect(Ai::DapFactory::ConfigurationFile).to receive(:new).once.and_call_original

        expect(state.sendable_by?(developer)).to be(true)
        expect(state.sendable_by?(developer)).to be(true)
      end

      it 'does not read the file when the user cannot send' do
        expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)

        expect(state.sendable_by?(guest)).to be(false)
        expect(state.sendable_by?(reporter)).to be(false)
        expect(state.sendable_by?(nil)).to be(false)
      end

      it 'does not read the file for a work item in the factory' do
        WorkItems::AgentPlan.enable_ai_planning_for(work_item)
        set_status('In progress')

        expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)
        expect(state.sendable_by?(developer)).to be(false)
      end

      it 'is false when the Software Factory is not available' do
        stub_feature_flags(dap_software_factory: false)

        expect(state.sendable_by?(developer)).to be(false)
      end
    end

    context 'when the active automations have no software_factory_enabled rule' do
      before do
        create_automation(status_filter('In progress'))
        create_automation(status_filter('Done', software_factory_rule), active: false)
      end

      it 'is false, and does not read the file' do
        expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)

        expect(state.sendable_by?(developer)).to be(false)
      end
    end

    context 'when the software_factory_enabled rule is in a nested rule group' do
      before do
        create_automation(nested_filter(
          { 'field' => 'status.name', 'operator' => 'in', 'value' => ['In progress'] },
          software_factory_rule
        ))
      end

      it 'is true' do
        expect(state.sendable_by?(developer)).to be(true)
      end
    end

    # Any group that holds the rule counts, whatever its match.
    context 'when the software_factory_enabled rule is in a match: any rule group' do
      before do
        create_automation({ 'work_item' => { 'match' => 'all', 'rules' => [
          { 'field' => 'status.name', 'operator' => 'in', 'value' => ['In progress'] },
          { 'type' => 'group', 'match' => 'any', 'rules' => [
            software_factory_rule,
            { 'field' => 'work_item_type_id', 'operator' => 'in', 'value' => [work_item.work_item_type_id] }
          ] }
        ] } })
      end

      it 'is true' do
        expect(state.sendable_by?(developer)).to be(true)
      end
    end

    context 'when the automation starts on the triage status only for other work item types' do
      before do
        task_type_id = create(:work_item, :task, project: project).work_item_type_id
        create_automation(status_filter('In progress', software_factory_rule,
          { 'field' => 'work_item_type_id', 'operator' => 'in', 'value' => [task_type_id] }))
      end

      it 'is false' do
        expect(state.sendable_by?(developer)).to be(false)
      end
    end

    context 'when the automation is inherited from the top-level group' do
      before do
        stub_feature_flags(ai_catalog_group_inherited_consumers: true)
        create(:ai_flow_trigger, :for_inheritance_consumer, group: group, event_types: work_item_event,
          filter: status_filter('In progress', software_factory_rule))
      end

      it 'is true' do
        expect(state.sendable_by?(developer)).to be(true)
      end
    end
  end
end
