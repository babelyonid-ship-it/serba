# frozen_string_literal: true

require 'spec_helper'

# rubocop:disable RSpec/FactoryBot/AvoidCreate -- the boundary chain, roles and feature settings are read from the database
RSpec.describe Ai::ModelBoundary::BlockedModelsAlertComponent, feature_category: :ai_abstraction_layer do
  include_context 'with a model boundary catalog'

  let_it_be(:organization) { create(:organization) }
  let_it_be(:group) { create(:group, path: 'acme', organization: organization) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: group) }

  let(:alert) { page.find('[data-testid="model-boundary-blocked-models-alert"]') }

  before do
    allow(Ai::Setting).to receive(:for_current_or_default_organization)
      .and_return(Ai::Setting.new(organization: organization))
  end

  def block_model(base_model)
    { 'base_model' => base_model, 'reason' => 'cost' }
  end

  context 'for a root group on GitLab.com' do
    let(:component) { described_class.new(current_user: owner, group: group) }
    let(:governance_path) { '/groups/acme/-/settings/gitlab_duo/model_governance' }

    before do
      stub_saas_features(gitlab_com_subscriptions: true)
      stub_licensed_features(code_suggestions: true)
      create(:gitlab_subscription_add_on_purchase, quantity: 50, namespace: group,
        add_on: create(:gitlab_subscription_add_on))
    end

    it 'renders nothing and fetches no catalog while the boundary is empty' do
      expect(::Ai::ModelSelection::ModelDefinitions).not_to receive(:fetch)

      render_inline(component)

      expect(page).to have_no_css('[role="alert"]')
    end

    it 'counts one blocked model in the singular and links to Model governance' do
      create(:ai_model_boundary, namespace: group, blocked_models: [block_model('gpt_6_astra')])

      render_inline(component)

      expect(alert[:role]).to eq('alert')
      expect(alert).to have_text('1 model is blocked by your Model governance settings.')
      expect(alert).to have_link('Model governance', href: governance_path, count: 1)
    end

    it 'counts blocked base models in the plural, including one with no recorded country' do
      create(:ai_model_boundary, namespace: group, excluded_developer_countries: ['CN'],
        blocked_models: [block_model('gpt_6_astra')])

      render_inline(component)

      expect(alert).to have_text('3 models are blocked by your Model governance settings.')
    end

    it 'renders nothing when the roster cannot be built' do
      create(:ai_model_boundary, namespace: group, blocked_models: [block_model('gpt_6_astra')])
      allow_next_instance_of(::Ai::ModelBoundary::RosterService) do |service|
        allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'down'))
      end

      render_inline(component)

      expect(page).to have_no_css('[role="alert"]')
    end

    it 'renders nothing when the catalog is unavailable' do
      create(:ai_model_boundary, namespace: group, blocked_models: [block_model('gpt_6_astra')])
      allow(::Ai::ModelSelection::ModelDefinitions).to receive(:fetch).and_return(
        ::Ai::ModelSelection::ModelDefinitions.new(ServiceResponse.error(message: 'down'))
      )

      render_inline(component)

      expect(page).to have_no_css('[role="alert"]')
    end

    it 'renders nothing with the model_boundary flag off' do
      create(:ai_model_boundary, namespace: group, blocked_models: [block_model('gpt_6_astra')])
      stub_feature_flags(model_boundary: false)

      render_inline(component)

      expect(page).to have_no_css('[role="alert"]')
    end

    it 'renders nothing for a user who cannot administer the group' do
      create(:ai_model_boundary, namespace: group, blocked_models: [block_model('gpt_6_astra')])

      render_inline(described_class.new(current_user: maintainer, group: group))

      expect(page).to have_no_css('[role="alert"]')
    end
  end
end
# rubocop:enable RSpec/FactoryBot/AvoidCreate
