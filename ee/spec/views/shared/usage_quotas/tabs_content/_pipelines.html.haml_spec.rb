# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/usage_quotas/tabs_content/pipelines', feature_category: :usage_visibility do
  include Ci::MinutesHelpers

  let_it_be_with_reload(:user) { create(:user, :with_namespace) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- compute minutes usage is persisted and updated
  let(:namespace) { user.namespace }
  let_it_be_with_reload(:project) { create(:project, namespace: user.namespace) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- project is persisted and updated

  let(:current_user) { user }
  let(:app_node) { Capybara.string(rendered).find('#js-pipeline-usage-app') }

  before do
    stub_licensed_features(pipelines_usage_quotas: true)
    stub_saas_features(gitlab_com_subscriptions: false)
    set_ci_minutes_used(namespace, 300, project: project)
    allow(view).to receive(:current_user).and_return(current_user)
    assign(:namespace, namespace)
  end

  context 'when instance runners are enabled and a limit is set' do
    before do
      project.update!(shared_runners_enabled: true)
      namespace.update!(shared_runners_minutes_limit: 500)
    end

    it 'renders the compute minutes data attributes', :aggregate_failures do
      render partial: 'shared/usage_quotas/tabs_content/pipelines'

      expect(app_node['data-ci-minutes-monthly-minutes-limit']).to eq('500')
      expect(app_node['data-ci-minutes-any-project-enabled']).to eq('true')
    end
  end

  context 'when instance runners are enabled and there is no limit' do
    before do
      project.update!(shared_runners_enabled: true)
      namespace.update!(shared_runners_minutes_limit: nil)
      stub_application_setting(shared_runners_minutes: 0)
    end

    it 'renders an unlimited monthly minutes limit', :aggregate_failures do
      render partial: 'shared/usage_quotas/tabs_content/pipelines'

      expect(app_node['data-ci-minutes-monthly-minutes-limit']).to eq(_('Unlimited'))
      expect(app_node['data-ci-minutes-any-project-enabled']).to eq('true')
    end
  end

  context 'when instance runners are disabled' do
    before do
      project.update!(shared_runners_enabled: false)
      namespace.update!(shared_runners_minutes_limit: 500)
    end

    it 'renders the limit as not supported', :aggregate_failures do
      render partial: 'shared/usage_quotas/tabs_content/pipelines'

      expect(app_node['data-ci-minutes-monthly-minutes-limit']).to eq(_('Not supported'))
      expect(app_node['data-ci-minutes-any-project-enabled']).to eq('false')
    end
  end

  context 'when the user cannot read compute minutes' do
    let(:current_user) { create(:user) } # rubocop:disable RSpec/FactoryBot/AvoidCreate -- policy check needs a persisted user distinct from the namespace owner

    it 'does not render the pipeline usage app' do
      render partial: 'shared/usage_quotas/tabs_content/pipelines'

      expect(Capybara.string(rendered)).to have_no_css('#js-pipeline-usage-app')
    end
  end

  context 'when the pipelines usage quotas feature is not licensed' do
    before do
      stub_licensed_features(pipelines_usage_quotas: false)
    end

    it 'does not render the pipeline usage app' do
      render partial: 'shared/usage_quotas/tabs_content/pipelines'

      expect(Capybara.string(rendered)).to have_no_css('#js-pipeline-usage-app')
    end
  end
end
