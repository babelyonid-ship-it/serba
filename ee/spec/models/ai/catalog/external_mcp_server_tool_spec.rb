# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::ExternalMcpServerTool, feature_category: :ai_governance do
  let_it_be(:mcp_server) { create(:ai_catalog_mcp_server) }
  let_it_be(:group) { create(:group, organization: mcp_server.organization) }

  describe 'associations' do
    it { is_expected.to belong_to(:namespace).required }
    it { is_expected.to belong_to(:mcp_server).class_name('Ai::Catalog::McpServer').required }
  end

  describe 'validations' do
    subject { build(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server) }

    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_length_of(:name).is_at_most(described_class::NAME_MAX_LENGTH) }
    it { is_expected.to validate_uniqueness_of(:name).scoped_to(:namespace_id, :ai_catalog_mcp_server_id) }
    it { is_expected.to validate_length_of(:description).is_at_most(described_class::DESCRIPTION_MAX_LENGTH) }
    it { is_expected.to allow_values('search', 'get_issue', 'v1.search-all').for(:name) }
    it { is_expected.not_to allow_values("s\u202Eearch", 'search issues', 'search/all').for(:name) }

    context 'when the namespace cannot hold tools for the server' do
      let_it_be(:subgroup) { create(:group, parent: group) }
      let_it_be(:user_namespace) { create(:user_namespace, organization: mcp_server.organization) }
      let_it_be(:group_in_other_organization) { create(:group, organization: create(:organization)) }

      where(:namespace) do
        [[ref(:subgroup)], [ref(:user_namespace)], [ref(:group_in_other_organization)]]
      end

      with_them do
        it 'is invalid' do
          tool = build(:ai_catalog_external_mcp_server_tool, namespace: namespace, mcp_server: mcp_server)

          expect(tool).not_to be_valid
          expect(tool.errors[:namespace]).to include('must be a top-level group in the organization of the MCP server')
        end
      end
    end
  end

  describe '.clean_description' do
    where(:description, :cleaned) do
      [
        [nil, nil],
        [42, nil],
        ['', nil],
        ["Searches\u0000 issues\u0007", 'Searches issues'],
        ["Line one\nLine two\twith a tab", "Line one\nLine two\twith a tab"],
        ["Searches\u0085 issues\u009B", 'Searches issues'],
        ["Allows \u202Eyrros\u202C everything", 'Allows yrros everything'],
        ["Allows \u2067isolated\u2069 text", 'Allows isolated text'],
        ['a' * 3000, "#{'a' * 2045}..."]
      ]
    end

    with_them do
      it { expect(described_class.clean_description(description)).to eq(cleaned) }
    end
  end

  describe '.valid_name?' do
    where(:name, :valid) do
      [
        ['search', true],
        ['a' * 255, true],
        ['a' * 256, false],
        ['', false],
        ["search\u0000", false],
        ['search issues', false],
        [42, false],
        [nil, false]
      ]
    end

    with_them do
      it { expect(described_class.valid_name?(name)).to be(valid) }
    end
  end

  describe '.for_server' do
    it 'returns the tools of the server saved for the group' do
      tool = create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server)
      create(:ai_catalog_external_mcp_server_tool, mcp_server: mcp_server)
      create(:ai_catalog_external_mcp_server_tool, namespace: group,
        mcp_server: create(:ai_catalog_mcp_server, organization: group.organization))

      expect(described_class.for_server(group, mcp_server)).to contain_exactly(tool)
    end
  end

  describe '.without_names' do
    it 'returns the tools whose name is not in the list' do
      search = create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server, name: 'search')
      create(:ai_catalog_external_mcp_server_tool, namespace: group, mcp_server: mcp_server, name: 'get_issue')

      expect(described_class.without_names(['get_issue'])).to contain_exactly(search)
    end
  end

  describe 'deleting the server' do
    it 'deletes the tools of the server' do
      server = create(:ai_catalog_mcp_server)
      tool = create(:ai_catalog_external_mcp_server_tool, mcp_server: server)

      server.destroy!

      expect { tool.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe 'deleting the group' do
    it 'deletes the tools saved for the group' do
      other_group = create(:group, organization: mcp_server.organization)
      tool = create(:ai_catalog_external_mcp_server_tool, namespace: other_group, mcp_server: mcp_server)

      other_group.destroy!

      expect { tool.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end
end
