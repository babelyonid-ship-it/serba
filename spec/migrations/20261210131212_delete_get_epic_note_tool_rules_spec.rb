# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe DeleteGetEpicNoteToolRules, feature_category: :ai_agents do
  let(:organizations) { table(:organizations) }
  let(:namespaces) { table(:namespaces) }
  let(:projects) { table(:projects) }
  let(:ai_tool_rules) { table(:ai_tool_rules) }

  let!(:organization) { organizations.create!(name: 'Org', path: 'org') }
  let!(:namespace) do
    namespaces.create!(name: 'group', path: 'group', type: 'Group', organization_id: organization.id)
  end

  let!(:project) do
    project_namespace = namespaces.create!(name: 'project', path: 'project', type: 'Project',
      organization_id: organization.id)

    projects.create!(name: 'project', path: 'project', namespace_id: namespace.id,
      project_namespace_id: project_namespace.id, organization_id: organization.id)
  end

  let!(:namespace_rule) { ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'get_epic_note', web_access: 2) }
  let!(:project_rule) do
    ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id, tool_name: 'get_epic_note',
      web_access: 1)
  end

  let!(:other_rule) { ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'list_epic_notes', web_access: 2) }

  describe '#up' do
    it 'deletes every get_epic_note rule and keeps the others', :aggregate_failures do
      expect(Gitlab::AppLogger).to receive(:info).with(
        hash_including(
          message: a_string_including('get_epic_note'),
          ai_tool_rule_id: namespace_rule.id,
          deleted_rule: hash_including(web_access: 2, local_access: nil, tool_source: nil)
        )
      )
      expect(Gitlab::AppLogger).to receive(:info).with(
        hash_including(message: a_string_including('get_epic_note'), ai_tool_rule_id: project_rule.id)
      )

      migrate!

      expect(ai_tool_rules.where(tool_name: 'get_epic_note')).not_to exist
      expect(other_rule.reload).to have_attributes(tool_name: 'list_epic_notes', web_access: 2)
    end

    context 'when the rows span several batches' do
      before do
        stub_const("#{described_class}::BATCH_SIZE", 2)
        ai_tool_rules.create!(namespace_id: namespace.id, project_id: create_other_project.id,
          tool_name: 'get_epic_note', local_access: 2)
      end

      def create_other_project
        project_namespace = namespaces.create!(name: 'other', path: 'other', type: 'Project',
          organization_id: organization.id)

        projects.create!(name: 'other', path: 'other', namespace_id: namespace.id,
          project_namespace_id: project_namespace.id, organization_id: organization.id)
      end

      it 'deletes the rows in every batch and keeps the others', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:info).exactly(3).times

        migrate!

        expect(ai_tool_rules.where(tool_name: 'get_epic_note')).not_to exist
        expect(other_rule.reload).to have_attributes(tool_name: 'list_epic_notes')
      end
    end
  end

  describe '#down' do
    it 'is a no-op' do
      migrate!

      expect { schema_migrate_down! }.not_to change { ai_tool_rules.count }
    end
  end
end
