# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ToolRules::McpGovernance, feature_category: :ai_agents do
  let_it_be(:namespace) { create(:group) }
  let_it_be(:project) { create(:project, group: namespace) }

  subject(:governance) { described_class.new([namespace]) }

  describe '#permission_for' do
    context 'when the flag is enabled' do
      before do
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace)
      end

      it 'reads the local_access column, matching an editor extension' do
        create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue',
          local_access: :deny, web_access: :allow)

        expect(governance.permission_for('create_issue')).to eq('deny')
      end

      it 'reads the web_access column on the web surface' do
        create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue',
          local_access: :deny, web_access: :allow)

        expect(described_class.new([namespace], surface: :web).permission_for('create_issue')).to eq('allow')
      end

      context 'on the background surface' do
        let(:background) { described_class.new([namespace], surface: ::Ai::ToolRules::GovernanceSurface::BACKGROUND) }

        before do
          create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue',
            web_access: :deny, background_access: :allow)
        end

        it 'reads the background_access column where the target has background governance' do
          stub_feature_flags(duo_workflow_background_tool_governance: namespace)

          expect(background.permission_for('create_issue')).to eq('allow')
        end

        it 'reads the flag on the top-level group of a project target' do
          stub_feature_flags(duo_workflow_background_tool_governance: namespace)

          expect(described_class.new([project], surface: ::Ai::ToolRules::GovernanceSurface::BACKGROUND)
            .permission_for('create_issue')).to eq('allow')
        end

        it 'reads the web_access column where the target has background governance off' do
          stub_feature_flags(duo_workflow_background_tool_governance: create(:group))

          expect(background.permission_for('create_issue')).to eq('deny')
        end
      end

      context 'on the messaging surface' do
        let(:messaging) { described_class.new([namespace], surface: ::Ai::ToolRules::GovernanceSurface::MESSAGING) }

        before do
          create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue',
            web_access: :deny, messaging_access: :allow)
        end

        it 'reads the messaging_access column where the target has the messaging surface' do
          stub_feature_flags(duo_tool_governance_messaging_surface: namespace)

          expect(messaging.permission_for('create_issue')).to eq('allow')
        end

        it 'reads the flag on the top-level group of a project target' do
          stub_feature_flags(duo_tool_governance_messaging_surface: namespace)

          expect(described_class.new([project], surface: ::Ai::ToolRules::GovernanceSurface::MESSAGING)
            .permission_for('create_issue')).to eq('allow')
        end

        # A Slack token from a group with the flag on must not apply this column to a target without it.
        it 'reads the web_access column where the target has the messaging surface off' do
          stub_feature_flags(duo_tool_governance_messaging_surface: create(:group))

          expect(messaging.permission_for('create_issue')).to eq('deny')
        end
      end

      it 'denies every tool for a refused caller, even without a rule' do
        governance = described_class.new([project], surface: ::Ai::ToolRules::GovernanceSurface::REFUSED)

        expect(governance.permission_for('create_issue')).to eq('deny')
        expect(governance.denied_by('create_issue')).to eq(project)
      end

      it 'falls back to the registry default when no rule exists' do
        expect(governance.permission_for('create_commit'))
          .to eq(::Ai::ToolRules::Registry.default_permission_of('create_commit'))
      end

      it 'applies the rules of the namespace it is given, with no caller involved' do
        other = create(:group)
        create(:ai_tool_rule, namespace: other, tool_name: 'create_issue', local_access: :deny)
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: other)

        expect(described_class.new([other]).permission_for('create_issue')).to eq('deny')
      end

      it 'climbs a subgroup to the root namespace its rules are stored against' do
        subgroup = create(:group, parent: namespace)
        create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :deny)

        expect(described_class.new([subgroup]).permission_for('create_issue')).to eq('deny')
      end

      it 'lets a project rule override an allow on its group' do
        create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :allow)
        create(:ai_tool_rule, namespace: namespace, project: project, tool_name: 'create_issue',
          local_access: :deny)

        expect(described_class.new([project]).permission_for('create_issue')).to eq('deny')
      end

      it 'still reads group rules when given a project with none of its own' do
        create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :deny)

        expect(described_class.new([project]).permission_for('create_issue')).to eq('deny')
      end

      it 'takes the most restrictive verdict across every container named' do
        allowing = create(:group)
        denying = create(:group)
        create(:ai_tool_rule, namespace: allowing, tool_name: 'create_issue', local_access: :allow)
        create(:ai_tool_rule, namespace: denying, tool_name: 'create_issue', local_access: :deny)
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: true)

        expect(described_class.new([allowing, denying]).permission_for('create_issue')).to eq('deny')
      end

      it 'is unaffected by the order the containers are named in' do
        allowing = create(:group)
        denying = create(:group)
        create(:ai_tool_rule, namespace: allowing, tool_name: 'create_issue', local_access: :allow)
        create(:ai_tool_rule, namespace: denying, tool_name: 'create_issue', local_access: :deny)
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: true)

        expect(described_class.new([denying, allowing]).permission_for('create_issue')).to eq('deny')
      end

      it 'reuses one resolution service across lookups' do
        expect(::Ai::ToolRules::ResolutionService).to receive(:new).once.and_call_original

        3.times { governance.permission_for('create_issue') }
      end

      context 'when local tool governance is disabled' do
        it 'still enforces the deny rule' do
          stub_feature_flags(duo_workflow_local_tool_governance: false)
          create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :deny)

          expect(governance.permission_for('create_issue')).to eq('deny')
        end
      end

      context 'with several containers under one namespace' do
        let_it_be(:subgroups) { create_list(:group, 3, parent: namespace) }
        let_it_be(:projects) { create_list(:project, 3, group: namespace) }

        before do
          create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :deny)
        end

        it 'reads the namespace rules once for sibling subgroups' do
          expect { described_class.new(subgroups).permission_for('create_issue') }
            .to issue_same_number_of_queries_as {
              described_class.new(subgroups.first(1)).permission_for('create_issue')
            }
        end

        it 'reads the namespace rules once for sibling projects' do
          expect { described_class.new(projects).permission_for('create_issue') }
            .not_to exceed_query_limit(4)
        end

        it 'reads the project rules once for a group with several ruled projects' do
          create(:ai_tool_rule, namespace: namespace, project: projects.first, tool_name: 'create_issue',
            local_access: :deny)

          control = ActiveRecord::QueryRecorder.new do
            described_class.new([namespace]).permission_for('create_issue')
          end

          projects.drop(1).each do |project|
            create(:ai_tool_rule, namespace: namespace, project: project, tool_name: 'create_issue',
              local_access: :deny)
          end

          expect { described_class.new([namespace]).permission_for('create_issue') }
            .not_to exceed_query_limit(control)
        end
      end
    end

    context 'when governance cannot apply' do
      before do
        create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :deny)
      end

      context 'without a namespace' do
        it 'returns nil without touching the rules' do
          stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace)

          expect(::Ai::ToolRules::ResolutionService).not_to receive(:new)

          expect(described_class.new([]).permission_for('create_issue')).to be_nil
        end
      end

      context 'when the flag is disabled' do
        it 'returns nil even where a deny rule exists' do
          stub_feature_flags(duo_mcp_server_governance_rule_enforcement: false)

          expect(governance.permission_for('create_issue')).to be_nil
        end

        it 'does not refuse a refused caller' do
          stub_feature_flags(duo_mcp_server_governance_rule_enforcement: false)
          governance = described_class.new([namespace], surface: ::Ai::ToolRules::GovernanceSurface::REFUSED)

          expect(governance.permission_for('create_issue')).to be_nil
        end
      end
    end
  end

  describe 'loading rules' do
    let_it_be(:other_project) { create(:project, group: namespace) }

    before do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace)
      create(:ai_tool_rule, namespace: namespace, project: other_project, tool_name: 'create_issue',
        local_access: :deny)
    end

    it 'loads only the rules of the named project when no group is named' do
      expect(::Ai::ToolRule).not_to receive(:within_namespace)

      expect(described_class.new([project]).permission_for('create_issue')).not_to eq('deny')
    end

    it 'loads every project rule when a group is named' do
      expect(described_class.new([namespace]).permission_for('create_issue')).to eq('deny')
    end

    it 'leaves project rules out when asked for the namespace alone' do
      expect(described_class.new([namespace], include_projects: false).permission_for('create_issue'))
        .not_to eq('deny')
    end
  end

  describe '.enabled_anywhere?' do
    it 'is true when the enforcement flag is enabled for some actor' do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace)

      expect(described_class.enabled_anywhere?).to be(true)
    end

    it 'is false when the enforcement flag is off for every actor' do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: false)

      expect(described_class.enabled_anywhere?).to be(false)
    end

    it 'is true when local tool governance is off for every actor' do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace,
        duo_workflow_local_tool_governance: false)

      expect(described_class.enabled_anywhere?).to be(true)
    end
  end

  describe '#explicit_permission_for' do
    before do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace)
    end

    it 'is nil when no rule exists, even though the default is ask' do
      expect(governance.permission_for('create_commit')).to eq('ask')
      expect(governance.explicit_permission_for('create_commit')).to be_nil
    end

    it 'returns the permission a rule sets' do
      create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :ask)

      expect(governance.explicit_permission_for('create_issue')).to eq('ask')
    end

    it 'takes the most restrictive rule across a group and its ruled projects' do
      create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :allow)
      create(:ai_tool_rule, namespace: namespace, project: project, tool_name: 'create_issue', local_access: :ask)

      expect(governance.explicit_permission_for('create_issue')).to eq('ask')
    end
  end

  describe '#denied_by' do
    before do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace)
    end

    it 'returns the project whose rule denies the tool' do
      create(:ai_tool_rule, namespace: namespace, project: project, tool_name: 'create_issue', local_access: :deny)

      expect(described_class.new([project]).denied_by('create_issue')).to eq(project)
    end

    it 'returns the group whose rule denies the tool' do
      create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :deny)

      expect(governance.denied_by('create_issue')).to eq(namespace)
    end

    it 'returns a ruled project under the named group when only the project denies the tool' do
      create(:ai_tool_rule, namespace: namespace, project: project, tool_name: 'create_issue', local_access: :deny)

      expect(governance.denied_by('create_issue')).to eq(project)
    end

    it 'returns nil when nothing denies the tool' do
      create(:ai_tool_rule, namespace: namespace, tool_name: 'create_issue', local_access: :allow)

      expect(governance.denied_by('create_issue')).to be_nil
    end
  end

  describe '.governs?' do
    it 'is true when the enforcement flag is enabled for the root namespace' do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace)

      expect(described_class.governs?(project)).to be(true)
    end

    it 'is false when the enforcement flag is disabled' do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: false)

      expect(described_class.governs?(project)).to be(false)
    end

    it 'is true when local tool governance is disabled' do
      stub_feature_flags(duo_mcp_server_governance_rule_enforcement: namespace,
        duo_workflow_local_tool_governance: false)

      expect(described_class.governs?(project)).to be(true)
    end
  end

  context 'with a private group' do
    let_it_be(:private_group) { create(:group, :private) }
    let_it_be(:private_project) { create(:project, :private, group: private_group) }
    let_it_be(:member) { create(:user, developer_of: private_group) }
    let_it_be(:outsider) { create(:user) }

    describe '.container_readable?' do
      it 'checks read_project for projects and read_group for groups', :aggregate_failures do
        expect(described_class.container_readable?(private_project, member)).to be(true)
        expect(described_class.container_readable?(private_project, outsider)).to be(false)
        expect(described_class.container_readable?(private_group, member)).to be(true)
        expect(described_class.container_readable?(private_group, outsider)).to be(false)
      end
    end

    describe '.check_denied' do
      before do
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: private_group)
        allow(::Ai::ToolRules::PayingGroup).to receive(:for).and_return(nil)
      end

      it 'returns nil when containers are unreadable' do
        expect(
          described_class.check_denied(
            containers: [private_project],
            tool_name: 'create_issue',
            current_user: outsider,
            access_token: nil
          )
        ).to be_nil
      end

      it 'returns nil when containers are ungoverned' do
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: false)

        expect(
          described_class.check_denied(
            containers: [private_project],
            tool_name: 'create_issue',
            current_user: member,
            access_token: nil
          )
        ).to be_nil
      end

      it 'returns denied: false when no rule denies the tool' do
        create(:ai_tool_rule, namespace: private_group, tool_name: 'create_issue', local_access: :allow)

        expect(
          described_class.check_denied(
            containers: [private_project],
            tool_name: 'create_issue',
            current_user: member,
            access_token: nil
          )
        ).to eq(denied: false)
      end

      it 'returns denied: true with denied_by when a readable container denies the tool' do
        create(:ai_tool_rule, namespace: private_group, project: private_project, tool_name: 'create_issue',
          local_access: :deny)

        expect(
          described_class.check_denied(
            containers: [private_project],
            tool_name: 'create_issue',
            current_user: member,
            access_token: nil
          )
        ).to eq(denied: true, denied_by: private_project.full_path)
      end

      it 'returns denied: true with refused: true on a refused caller surface' do
        allow(::Ai::ToolRules::McpCallerSurface)
          .to receive(:for)
          .with(nil, member)
          .and_return(::Ai::ToolRules::GovernanceSurface::REFUSED)

        expect(
          described_class.check_denied(
            containers: [private_project],
            tool_name: 'create_issue',
            current_user: member,
            access_token: nil
          )
        ).to eq(denied: true, refused: true)
      end

      it 'applies governed paying group rules and hides unreadable denier paths' do
        paying_group = create(:group, :private)
        stub_feature_flags(duo_mcp_server_governance_rule_enforcement: paying_group)
        create(:ai_tool_rule, namespace: paying_group, tool_name: 'create_issue', local_access: :deny)
        allow(::Ai::ToolRules::PayingGroup)
          .to receive(:for)
          .with(user: member, container: private_project)
          .and_return(paying_group)

        expect(
          described_class.check_denied(
            containers: [private_project],
            tool_name: 'create_issue',
            current_user: member,
            access_token: nil
          )
        ).to eq(denied: true, denied_by: nil)
      end
    end
  end
end
