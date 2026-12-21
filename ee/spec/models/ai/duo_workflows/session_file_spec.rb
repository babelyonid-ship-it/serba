# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::SessionFile, feature_category: :duo_agent_platform do
  subject(:session_file) { build(:duo_workflows_session_file) }

  describe 'associations' do
    it { is_expected.to belong_to(:workflow).class_name('Ai::DuoWorkflows::Workflow') }
    it { is_expected.to belong_to(:project).optional }
    it { is_expected.to belong_to(:namespace).optional }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:size) }
    it { is_expected.to validate_numericality_of(:size).is_greater_than_or_equal_to(0) }
    it { is_expected.to validate_numericality_of(:size).is_less_than_or_equal_to(described_class::MAX_SIZE) }
    it { is_expected.to validate_presence_of(:file) }
    it { is_expected.to validate_presence_of(:content_type) }
    it { is_expected.to validate_length_of(:content_type).is_at_most(255) }
    it { is_expected.to validate_inclusion_of(:content_type).in_array(described_class::ALLOWED_CONTENT_TYPES) }

    describe 'filename length' do
      # Stubbed: assigning a name this long fails when CarrierWave caches it to disk.
      before do
        allow(session_file.file).to receive(:filename).and_return(filename)
      end

      context 'when the filename is at the limit' do
        let(:filename) { 'a' * described_class::MAX_FILENAME_LENGTH }

        it { is_expected.to be_valid }
      end

      context 'when the filename is over the limit in bytes but not in characters' do
        let(:filename) { 'é' * ((described_class::MAX_FILENAME_LENGTH / 2) + 1) }

        it 'is invalid', :aggregate_failures do
          expect(session_file).not_to be_valid
          expect(session_file.errors[:file]).to include('name is too long (maximum is 255 bytes)')
        end
      end
    end

    describe 'file count limit' do
      let_it_be(:user) { create(:user) }
      let_it_be(:workflow) { create(:duo_workflows_workflow, user: user) }
      let_it_be(:other_workflow) { create(:duo_workflows_workflow, user: user) }

      subject(:session_file) { build(:duo_workflows_session_file, workflow: workflow) }

      before_all do
        create(:duo_workflows_session_file, workflow: workflow)
        create(:duo_workflows_session_file, workflow: other_workflow)
      end

      it { is_expected.to be_valid }

      context 'when the user has reached their limit across workflows' do
        before do
          stub_const("#{described_class}::MAX_FILES_PER_USER", 2)
        end

        it 'is invalid', :aggregate_failures do
          expect(session_file).not_to be_valid
          expect(session_file.errors[:base]).to include('User has reached the limit of 2 files')
          expect(session_file.errors.of_kind?(:base, :file_count_limit_reached)).to be(true)
        end

        it 'bounds the count at the limit' do
          recorder = ActiveRecord::QueryRecorder.new { session_file.valid? }

          expect(recorder.log).to include(a_string_matching(/SELECT COUNT.*LIMIT 2/))
        end
      end

      context 'when another user has reached their limit' do
        before do
          stub_const("#{described_class}::MAX_FILES_PER_USER", 1)
        end

        subject(:session_file) { build(:duo_workflows_session_file) }

        it { is_expected.to be_valid }
      end
    end
  end

  describe 'file storage' do
    it 'stores the file at the record id path' do
      session_file = create(:duo_workflows_session_file)

      expect(session_file.file.path).to end_with("ai/duo_workflows/session_file/file/#{session_file.id}/dk.png")
    end
  end

  describe 'sharding key' do
    let_it_be(:project) { create(:project) }
    let_it_be(:group) { create(:group) }

    it 'uses the workflow project for a project-level session' do
      workflow = create(:duo_workflows_workflow, project: project)

      expect(create(:duo_workflows_session_file, workflow: workflow))
        .to have_attributes(project_id: project.id, namespace_id: nil)
    end

    it 'uses the workflow namespace for a namespace-level session' do
      workflow = create(:duo_workflows_workflow, project: nil, namespace: group)

      expect(create(:duo_workflows_session_file, workflow: workflow))
        .to have_attributes(project_id: nil, namespace_id: group.id)
    end
  end

  describe '.id_and_filename_pairs' do
    it 'returns the id and stored filename of each existing row' do
      session_file = create(:duo_workflows_session_file)

      expect(described_class.id_and_filename_pairs([session_file.id, non_existing_record_id]))
        .to contain_exactly([session_file.id, 'dk.png'])
    end
  end

  describe 'scopes' do
    let_it_be(:active) { create(:duo_workflows_session_file) }
    let_it_be(:orphaned) { create(:duo_workflows_session_file).tap { |file| file.workflow.delete } }
    let_it_be(:archived) do
      create(:duo_workflows_session_file,
        workflow: create(:duo_workflows_workflow,
          created_at: (Ai::DuoWorkflows::CHECKPOINT_RETENTION_DAYS + 1).days.ago))
    end

    describe '.orphaned' do
      it 'returns files whose workflow was deleted' do
        expect(described_class.orphaned).to contain_exactly(orphaned)
      end
    end

    describe '.for_archived_workflows' do
      it 'returns files whose workflow is archived' do
        expect(described_class.for_archived_workflows).to contain_exactly(archived)
      end
    end
  end

  describe 'when the workflow is deleted' do
    it 'keeps the row and nullifies workflow_id' do
      session_file = create(:duo_workflows_session_file)

      session_file.workflow.delete

      expect(session_file.reload.workflow_id).to be_nil
    end
  end

  describe 'when the project is deleted' do
    it 'keeps the row and nullifies workflow_id through the workflow cascade' do
      project = create(:project)
      session_file = create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow, project: project))

      project.delete

      expect(session_file.reload).to have_attributes(workflow_id: nil, project_id: project.id)
    end
  end

  describe 'Geo replication', feature_category: :geo_replication do
    describe 'associations' do
      it 'has one verification state table class' do
        is_expected
          .to have_one(:duo_workflows_session_file_state)
          .class_name('Geo::DuoWorkflowsSessionFileState')
          .inverse_of(:duo_workflows_session_file)
          .autosave(false)
      end
    end

    include_examples 'a verifiable model for verification state' do
      before do
        stub_uploads_object_storage(Ai::DuoWorkflows::SessionFileUploader)
      end

      let(:verifiable_model_record) { build(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow)) }

      let(:unverifiable_model_record) do
        build(:duo_workflows_session_file, :remote_store, workflow: create(:duo_workflows_workflow))
      end
    end

    describe '.create_verification_details_for' do
      it 'creates state rows for files whose project or namespace was deleted', :aggregate_failures do
        project = create(:project)
        group = create(:group)
        project_file = create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow, project: project))
        group_file = create(:duo_workflows_session_file,
          workflow: create(:duo_workflows_workflow, project: nil, namespace: group))

        project.delete
        group.delete

        expect { described_class.create_verification_details_for([project_file.id, group_file.id]) }
          .to change { Geo::DuoWorkflowsSessionFileState.count }.by(2)
        expect(Geo::DuoWorkflowsSessionFileState.find(project_file.id).project_id).to eq(project.id)
        expect(Geo::DuoWorkflowsSessionFileState.find(group_file.id).namespace_id).to eq(group.id)
      end
    end

    describe 'replication/verification' do
      let_it_be(:group_1) { create(:group, organization: create(:organization)) }
      let_it_be(:group_2) { create(:group, organization: create(:organization)) }
      let_it_be(:nested_group_1) { create(:group, parent: group_1) }
      let_it_be(:project_1) { create(:project, group: group_1) }
      let_it_be(:project_3) { create(:project, group: group_2) }

      let_it_be(:first_replicable_and_in_selective_sync) do
        create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow, project: project_1))
      end

      # Namespace-level session, matched through namespace_id instead of project_id
      let_it_be(:second_replicable_and_in_selective_sync) do
        create(:duo_workflows_session_file,
          workflow: create(:duo_workflows_workflow, project: nil, namespace: nested_group_1))
      end

      let_it_be(:third_replicable_on_object_storage_and_in_selective_sync) do
        RSpec::Mocks.with_temporary_scope do
          stub_uploads_object_storage(Ai::DuoWorkflows::SessionFileUploader, enabled: true)
          create(:duo_workflows_session_file, :remote_store,
            workflow: create(:duo_workflows_workflow, project: project_1))
        end
      end

      let_it_be(:last_replicable_and_not_in_selective_sync) do
        create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow, project: project_3))
      end

      include_examples 'Geo Framework selective sync behavior'
    end

    # The shared examples skip shards for blob replicators, but this scope has its own shard branch.
    describe '.selective_sync_scope' do
      context 'with selective sync by shard' do
        let_it_be(:secondary) do
          create(:geo_node, :secondary, selective_sync_type: 'shards', selective_sync_shards: ['broken'])
        end

        let_it_be(:synced_group) { create(:group) }
        let_it_be(:synced_subgroup) { create(:group, parent: synced_group) }
        let_it_be(:unsynced_group) { create(:group) }
        let_it_be(:project_on_shard) { create(:project, :broken_storage, group: synced_subgroup) }
        let_it_be(:project_off_shard) { create(:project, group: unsynced_group) }

        it 'returns files of projects on the shard and of those projects namespaces and ancestors' do
          project_file = create(:duo_workflows_session_file,
            workflow: create(:duo_workflows_workflow, project: project_on_shard))
          ancestor_file = create(:duo_workflows_session_file,
            workflow: create(:duo_workflows_workflow, project: nil, namespace: synced_group))
          create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow, project: project_off_shard))
          create(:duo_workflows_session_file,
            workflow: create(:duo_workflows_workflow, project: nil, namespace: unsynced_group))

          expect(described_class.selective_sync_scope(secondary)).to contain_exactly(project_file, ancestor_file)
        end
      end
    end
  end

  describe 'when the namespace is deleted' do
    it 'keeps the row and nullifies workflow_id through the workflow cascade' do
      group = create(:group)
      session_file = create(:duo_workflows_session_file,
        workflow: create(:duo_workflows_workflow, project: nil, namespace: group))

      group.delete

      expect(session_file.reload).to have_attributes(workflow_id: nil, namespace_id: group.id)
    end
  end
end
