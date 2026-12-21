# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Projects::GetProjectTool, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) do
    create(:project, :public, developers: [user])
  end

  let(:params) { { project_id: project.id.to_s, include: ['software_factory_stages'] } }
  let(:tool) { described_class.new(current_user: user, params: params, access_token: nil) }

  before_all { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  before do
    stub_licensed_features(work_item_status: true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
    stub_ee_application_setting(duo_features_enabled: true)

    stage = { 'enabled' => true, 'manual' => false, 'checkpoint' => false, 'mark_merge_requests_ready' => false }
    definition = { 'schema' => 2, 'name' => 'D', 'status' => { 'triage' => 'To do', 'build' => 'In progress' },
                   'stages' => { 'triage' => stage, 'build' => stage },
                   'system' => { 'definition_version' => 1 }, 'yaml_definition' => "schema: 2\nname: D\n" }
    item = create(:ai_catalog_software_factory, :restricted, project: project,
      versions: build_list(:ai_catalog_software_factory_version, 1, :released, item: nil, version: '1.0.0',
        definition: definition))
    create(:ai_catalog_item_consumer, project: project, item: item)
  end

  it 'returns the enabled Software Factory stages with the software_factory_stages facet', :aggregate_failures do
    result = tool.execute

    expect(result[:isError]).to be(false)
    expect(result[:structuredContent][:software_factory_stages]).to eq(
      [{ key: 'triage', status: 'To do' }, { key: 'build', status: 'In progress' }])
  end

  context 'without the facet' do
    let(:params) { { project_id: project.id.to_s } }

    it 'omits software_factory_stages' do
      expect(tool.execute[:structuredContent]).not_to have_key(:software_factory_stages)
    end
  end
end
