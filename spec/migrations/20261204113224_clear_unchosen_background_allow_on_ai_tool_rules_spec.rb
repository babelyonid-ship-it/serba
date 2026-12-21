# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe ClearUnchosenBackgroundAllowOnAiToolRules, migration: :gitlab_main_org, feature_category: :ai_agents do
  let(:organizations) { table(:organizations) }
  let(:namespaces) { table(:namespaces) }
  let(:projects) { table(:projects) }
  let(:ai_tool_rules) { table(:ai_tool_rules) }

  let(:allow_level) { described_class::ALLOW }
  let(:ask_level) { described_class::ASK }
  let(:deny_level) { described_class::DENY }

  let!(:organization) { organizations.create!(name: 'Org', path: 'org') }
  let!(:namespace) do
    namespaces.create!(name: 'group', path: 'group', type: 'Group', organization_id: organization.id)
  end

  let!(:project) do
    project_namespace = namespaces.create!(name: 'project', path: 'project', type: 'Project',
      parent_id: namespace.id, organization_id: organization.id)
    projects.create!(name: 'project', path: 'project', namespace_id: namespace.id,
      project_namespace_id: project_namespace.id, organization_id: organization.id)
  end

  def project_rule(tool_name: 'create_issue', **access)
    ai_tool_rules.create!(namespace_id: namespace.id, project_id: project.id, tool_name: tool_name, **access)
  end

  before do
    stub_const("#{described_class}::BATCH_SIZE", 2)
  end

  describe '#up' do
    it 'clears Background Allow on a project rule with Cloud Ask' do
      rule = project_rule(web_access: ask_level, local_access: allow_level, background_access: allow_level)

      migrate!

      expect(rule.reload.background_access).to be_nil
    end

    it 'clears Background Allow on a project rule with Cloud Deny' do
      rule = project_rule(web_access: deny_level, local_access: deny_level, background_access: allow_level)

      migrate!

      expect(rule.reload.background_access).to be_nil
    end

    it 'keeps a group rule, which the old page never wrote in full' do
      rule = ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'create_issue',
        web_access: ask_level, local_access: ask_level, background_access: allow_level)

      expect { migrate! }.not_to change { rule.reload.background_access }
    end

    it 'keeps Background Allow copied from a group rule that allows the tool' do
      ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'create_issue',
        web_access: ask_level, background_access: allow_level)
      rule = project_rule(web_access: ask_level, local_access: allow_level, background_access: allow_level)

      expect { migrate! }.not_to change { rule.reload.background_access }
    end

    it 'clears Background Allow when the project set a stricter Cloud value than the group rule' do
      ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'create_issue',
        web_access: ask_level, background_access: allow_level)
      rule = project_rule(web_access: deny_level, local_access: allow_level, background_access: allow_level)

      migrate!

      expect(rule.reload.background_access).to be_nil
    end

    it 'clears Background Allow when the group rule has no Cloud value' do
      ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'create_issue', local_access: ask_level,
        background_access: allow_level)
      rule = project_rule(web_access: ask_level, local_access: allow_level, background_access: allow_level)

      migrate!

      expect(rule.reload.background_access).to be_nil
    end

    it 'clears Background Allow when only another tool has a group Background Allow' do
      ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'create_issue', web_access: ask_level)
      ai_tool_rules.create!(namespace_id: namespace.id, tool_name: 'create_merge_request',
        web_access: ask_level, background_access: allow_level)
      rule = project_rule(web_access: ask_level, local_access: allow_level, background_access: allow_level)

      migrate!

      expect(rule.reload.background_access).to be_nil
    end

    it 'keeps a project rule with no Local value, which the old page always wrote' do
      rule = project_rule(web_access: ask_level, background_access: allow_level)

      expect { migrate! }.not_to change { rule.reload.background_access }
    end

    it 'keeps Background Allow when Cloud allows the tool' do
      rule = project_rule(web_access: allow_level, local_access: allow_level, background_access: allow_level)

      expect { migrate! }.not_to change { rule.reload.background_access }
    end

    it 'keeps Background Deny' do
      rule = project_rule(web_access: ask_level, local_access: ask_level, background_access: deny_level)

      expect { migrate! }.not_to change { rule.reload.background_access }
    end

    it 'clears matching rows in every batch, including a partly full last one', :aggregate_failures do
      first = project_rule(tool_name: 'tool_1', web_access: ask_level, local_access: allow_level,
        background_access: allow_level)
      kept = project_rule(tool_name: 'tool_2', web_access: allow_level, local_access: allow_level,
        background_access: allow_level)
      middle = project_rule(tool_name: 'tool_3', web_access: deny_level, local_access: allow_level,
        background_access: allow_level)
      kept_too = project_rule(tool_name: 'tool_4', web_access: ask_level, background_access: allow_level)
      last = project_rule(tool_name: 'tool_5', web_access: ask_level, local_access: ask_level,
        background_access: allow_level)

      migrate!

      expect([first, middle, last].map { |rule| rule.reload.background_access }).to all(be_nil)
      expect([kept, kept_too].map { |rule| rule.reload.background_access }).to all(eq(allow_level))
    end

    it 'touches only the cleared rows and changes nothing on a second run', :aggregate_failures do
      cleared = project_rule(web_access: ask_level, local_access: allow_level, background_access: allow_level)
      kept = project_rule(tool_name: 'create_merge_request', web_access: allow_level, local_access: allow_level,
        background_access: allow_level)
      original_updated_at = 1.day.ago
      ai_tool_rules.where(id: [cleared.id, kept.id]).update_all(updated_at: original_updated_at)

      migrate!
      cleared_updated_at = cleared.reload.updated_at

      expect(cleared_updated_at).to be > original_updated_at
      expect(kept.reload.updated_at).to be_within(1.second).of(original_updated_at)

      described_class.new.up

      expect(cleared.reload.background_access).to be_nil
      expect(cleared.reload.updated_at).to eq(cleared_updated_at)
    end
  end
end
