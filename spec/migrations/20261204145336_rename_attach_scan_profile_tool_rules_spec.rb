# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe RenameAttachScanProfileToolRules, feature_category: :ai_agents do
  let(:organizations) { table(:organizations) }
  let(:namespaces) { table(:namespaces) }
  let(:projects) { table(:projects) }
  let(:ai_tool_rules) { table(:ai_tool_rules) }

  let!(:organization) { organizations.create!(name: 'Org', path: 'org') }
  let!(:namespace) do
    namespaces.create!(name: 'group', path: 'group', type: 'Group', organization_id: organization.id)
  end

  def create_project(path)
    project_namespace = namespaces.create!(name: path, path: path, type: 'Project', organization_id: organization.id)

    projects.create!(name: path, path: path, namespace_id: namespace.id,
      project_namespace_id: project_namespace.id, organization_id: organization.id)
  end

  describe '#up' do
    context 'when there is no conflicting attach_security_scan_profile row' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', tool_source: 'mcp',
          web_access: 2)
      end

      it 'renames the row to attach_security_scan_profile' do
        migrate!

        expect(old_rule.reload).to have_attributes(tool_name: 'attach_security_scan_profile', tool_source: 'gitlab')
      end
    end

    context 'when an attach_security_scan_profile row already exists for the same namespace/project' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile',
          web_access: 2, local_access: 0, background_access: 2)
      end

      let!(:existing_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile',
          web_access: 0, local_access: 1, messaging_access: 1)
      end

      it 'merges the old row into the existing row, keeping the stricter value per column', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:warn).once.with(
          hash_including(
            message: a_string_including('Merged attach_scan_profile'),
            ai_tool_rule_id: old_rule.id,
            deleted_rule_access: {
              'web_access' => 2, 'local_access' => 0, 'background_access' => 2, 'messaging_access' => nil
            }
          )
        ).and_call_original

        migrate!

        expect(ai_tool_rules.where(id: old_rule.id)).not_to exist
        expect(existing_rule.reload).to have_attributes(
          tool_name: 'attach_security_scan_profile',
          web_access: 2, local_access: 1, background_access: 2, messaging_access: 2
        )
      end
    end

    context 'when the existing row has an unset messaging_access that falls back to a web Deny' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile',
          web_access: 0, messaging_access: 0)
      end

      let!(:existing_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile', web_access: 2)
      end

      it 'keeps messaging denied' do
        migrate!

        expect(existing_rule.reload).to have_attributes(web_access: 2, messaging_access: 2)
      end
    end

    context 'when the existing row has an unset background_access that falls back to a web Deny' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', background_access: 0)
      end

      let!(:existing_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile', web_access: 2)
      end

      it 'keeps background denied' do
        migrate!

        expect(existing_rule.reload).to have_attributes(web_access: 2, background_access: 2)
      end
    end

    context 'when the old row has an unset background_access that falls back to a web Ask' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', web_access: 1)
      end

      let!(:existing_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile',
          background_access: 0)
      end

      it 'keeps background denied' do
        migrate!

        expect(existing_rule.reload).to have_attributes(web_access: 1, background_access: 2)
      end
    end

    context 'when the existing row leaves a column unset that the old row sets' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile',
          web_access: 0, background_access: 0)
      end

      let!(:existing_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile', local_access: 2)
      end

      it 'takes the old row value, as a plain rename would' do
        migrate!

        expect(existing_rule.reload).to have_attributes(web_access: 0, local_access: 2, background_access: 0)
      end
    end

    context 'when neither row sets messaging_access' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', web_access: 2)
      end

      let!(:existing_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile', web_access: 0)
      end

      it 'leaves messaging_access unset, so it keeps following web_access' do
        migrate!

        expect(existing_rule.reload).to have_attributes(web_access: 2, messaging_access: nil)
      end
    end

    context 'when an attach_security_scan_profile row is created concurrently, after the conflict check' do
      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile',
          web_access: 2, local_access: 2, background_access: 2)
      end

      before do
        # Simulates a concurrent admin edit: the first conflict check creates the new-name row and returns nil,
        # so the rename hits a real unique violation. Later find_by calls run unstubbed.
        call_count = 0
        allow(described_class::MigrationAiToolRule).to receive(:find_by).and_wrap_original do |original, **args|
          call_count += 1

          if call_count == 1
            ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile',
              web_access: 1)
            nil
          else
            original.call(**args)
          end
        end
      end

      it 'merges the old row into the concurrently created row instead of raising', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:warn).once.with(
          hash_including(message: a_string_including('Merged attach_scan_profile'), ai_tool_rule_id: old_rule.id)
        ).and_call_original

        expect { migrate! }.not_to raise_error

        expect(ai_tool_rules.where(id: old_rule.id)).not_to exist
        existing_rule = ai_tool_rules.find_by(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile')
        expect(existing_rule).to have_attributes(web_access: 2, local_access: 2, background_access: 2)
      end
    end

    context 'when an attach_security_scan_profile row exists in the same namespace but a different project' do
      let!(:project_a) { create_project('project-a') }
      let!(:project_b) { create_project('project-b') }

      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, project_id: project_a.id,
          tool_name: 'attach_scan_profile', web_access: 0)
      end

      let!(:unrelated_new_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, project_id: project_b.id,
          tool_name: 'attach_security_scan_profile', web_access: 1)
      end

      it 'renames the old row, since the conflict check is scoped per project' do
        migrate!

        expect(old_rule.reload.tool_name).to eq('attach_security_scan_profile')
        expect(unrelated_new_rule.reload.tool_name).to eq('attach_security_scan_profile')
      end
    end

    context 'when an attach_security_scan_profile row already exists for the same project' do
      let!(:project) { create_project('project') }

      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id, tool_name: 'attach_scan_profile',
          web_access: 2, local_access: 0)
      end

      let!(:existing_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
          tool_name: 'attach_security_scan_profile', web_access: 0, local_access: 1)
      end

      it 'merges the old row into the existing project row', :aggregate_failures do
        migrate!

        expect(ai_tool_rules.where(id: old_rule.id)).not_to exist
        expect(existing_rule.reload).to have_attributes(web_access: 2, local_access: 1)
      end
    end

    context 'when a project rule ends up looser than the namespace rule' do
      let!(:project) { create_project('project') }

      shared_examples 'clamps the project rule to the namespace rule' do
        it 'raises the looser columns to the namespace values', :aggregate_failures do
          migrate!

          project_rule = ai_tool_rules.find_by(project_id: project.id, tool_name: 'attach_security_scan_profile')
          expect(project_rule).to have_attributes(web_access: 2, local_access: 1, background_access: nil)
        end
      end

      context 'when the namespace has the new name and the project has the old name' do
        before do
          ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile',
            web_access: 2, local_access: 0, background_access: 2)
          ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
            tool_name: 'attach_scan_profile', web_access: 0, local_access: 1)
        end

        it_behaves_like 'clamps the project rule to the namespace rule'
      end

      context 'when the namespace has the old name and the project has the new name' do
        before do
          ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile',
            web_access: 2, local_access: 0, background_access: 2)
          ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
            tool_name: 'attach_security_scan_profile', web_access: 0, local_access: 1)
        end

        it_behaves_like 'clamps the project rule to the namespace rule'
      end

      context 'when both rows have the old name and the project background_access is looser' do
        before do
          ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', background_access: 2)
          ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
            tool_name: 'attach_scan_profile', web_access: 2, background_access: 0)
        end

        it 'renames both and raises background_access, leaving the stricter web_access alone' do
          migrate!

          project_rule = ai_tool_rules.find_by(project_id: project.id, tool_name: 'attach_security_scan_profile')
          expect(project_rule).to have_attributes(web_access: 2, background_access: 2)
        end
      end

      context 'when the project messaging_access is looser than the namespace web Deny it falls back to' do
        before do
          ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', web_access: 2)
          ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
            tool_name: 'attach_security_scan_profile', messaging_access: 0)
        end

        it 'raises messaging_access to the namespace effective value' do
          migrate!

          project_rule = ai_tool_rules.find_by(project_id: project.id, tool_name: 'attach_security_scan_profile')
          expect(project_rule.messaging_access).to eq(2)
        end
      end

      context 'when the project background_access is looser than the namespace web Deny it falls back to' do
        before do
          ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', web_access: 2)
          ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
            tool_name: 'attach_security_scan_profile', background_access: 0)
        end

        it 'raises background_access to the namespace effective value' do
          migrate!

          project_rule = ai_tool_rules.find_by(project_id: project.id, tool_name: 'attach_security_scan_profile')
          expect(project_rule.background_access).to eq(2)
        end
      end

      context 'when raising web_access on a project rule that leaves the fallback columns unset' do
        before do
          ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile',
            web_access: 2, background_access: 0, messaging_access: 0)
          ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
            tool_name: 'attach_scan_profile', web_access: 0)
        end

        it 'pins messaging_access and background_access to the values enforced before' do
          migrate!

          project_rule = ai_tool_rules.find_by(project_id: project.id, tool_name: 'attach_security_scan_profile')
          expect(project_rule).to have_attributes(web_access: 2, background_access: 0, messaging_access: 0)
        end
      end
    end

    context 'when a namespace had no attach_scan_profile row' do
      let!(:project) { create_project('project') }

      let!(:project_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id,
          tool_name: 'attach_security_scan_profile', web_access: 0)
      end

      before do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_security_scan_profile', web_access: 2)
      end

      it 'leaves its project rules unchanged' do
        migrate!

        expect(project_rule.reload.web_access).to eq(0)
      end
    end

    context 'when rows belong to different namespaces' do
      let!(:other_namespace) do
        namespaces.create!(name: 'other', path: 'other', type: 'Group', organization_id: organization.id)
      end

      let!(:old_rule) do
        ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', web_access: 0)
      end

      let!(:unrelated_new_rule) do
        ai_tool_rules.create!(namespace_id: other_namespace.id, tool_name: 'attach_security_scan_profile',
          web_access: 1)
      end

      it 'renames the old row, since the conflict check is scoped per namespace' do
        migrate!

        expect(old_rule.reload.tool_name).to eq('attach_security_scan_profile')
        expect(unrelated_new_rule.reload.tool_name).to eq('attach_security_scan_profile')
      end
    end
  end

  describe '#down' do
    it 'is a no-op' do
      old_rule = ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'attach_scan_profile', web_access: 0)

      migrate!
      schema_migrate_down!

      expect(old_rule.reload.tool_name).to eq('attach_security_scan_profile')
    end
  end
end
